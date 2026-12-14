package com.gnahz.schedu.widget

import android.content.Context
import android.graphics.Bitmap
import android.net.http.SslError
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.webkit.ConsoleMessage
import android.webkit.CookieManager
import android.webkit.SslErrorHandler
import android.webkit.WebChromeClient
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebSettings
import android.webkit.WebStorage
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.webkit.ScriptHandler
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature
import io.flutter.BuildConfig
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import org.json.JSONObject
import java.util.UUID

private const val VIEW_TYPE = "com.gnahz.schedu/flutter_webview"

class FlutterWebViewFactory(private val messenger: BinaryMessenger) :
    PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        @Suppress("UNCHECKED_CAST")
        val params = args as? Map<String, Any?>
        return FlutterWebViewPlatformView(context, messenger, viewId, params)
    }
}

private class FlutterWebViewPlatformView(
    context: Context,
    messenger: BinaryMessenger,
    viewId: Int,
    params: Map<String, Any?>?
) : PlatformView {

    private val defaultUserAgent = WebSettings.getDefaultUserAgent(context)
    private val desktopUserAgent =
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/85.0.4183.121 Safari/537.36"
    private val methodChannel = MethodChannel(messenger, "${VIEW_TYPE}_$viewId")
    private val extraHeaders = mapOf("X-Requested-With" to "")
    private val frameBridgeToken = UUID.randomUUID().toString().replace("-", "")
    private var frameScriptHandler: ScriptHandler? = null

    private val webView = WebView(context).apply webview@ {
        settings.apply {
            javaScriptEnabled = true
            javaScriptCanOpenWindowsAutomatically = true
            useWideViewPort = true
            loadWithOverviewMode = true
            cacheMode = WebSettings.LOAD_DEFAULT
            domStorageEnabled = true
            databaseEnabled = true
            builtInZoomControls = true
            displayZoomControls = false
            layoutAlgorithm = WebSettings.LayoutAlgorithm.NORMAL
            loadsImagesAutomatically = true
            mixedContentMode = WebSettings.MIXED_CONTENT_ALWAYS_ALLOW
            userAgentString = defaultUserAgent
        }
        CookieManager.getInstance().apply {
            setAcceptCookie(true)
            setAcceptThirdPartyCookies(this@webview, true)
        }
        webViewClient = object : WebViewClient() {
            override fun onPageStarted(view: WebView?, url: String?, favicon: Bitmap?) {
                sendEvent("onPageStarted", mapOf("url" to url))
            }

            override fun onPageFinished(view: WebView?, url: String?) {
                sendEvent(
                    "onPageFinished",
                    mapOf(
                        "url" to url,
                        "title" to view?.title
                    )
                )
            }

            override fun onReceivedError(
                view: WebView?,
                request: WebResourceRequest?,
                error: WebResourceError?
            ) {
                val description = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    error?.description?.toString() ?: "Unknown error"
                } else {
                    "Unknown error"
                }
                sendEvent(
                    "onWebResourceError",
                    mapOf("description" to description)
                )
            }

            override fun onReceivedSslError(
                view: WebView?,
                handler: SslErrorHandler?,
                error: SslError?
            ) {
                handler?.proceed()
            }

            override fun shouldOverrideUrlLoading(view: WebView?, request: WebResourceRequest?): Boolean {
                request?.url?.toString()?.let {
                    if (it.startsWith("http://") || it.startsWith("https://")) {
                        view?.loadUrl(it, extraHeaders)
                    }
                }
                return true
            }

        }
        webChromeClient = object : WebChromeClient() {
            override fun onProgressChanged(view: WebView?, newProgress: Int) {
                var progress = 0.0
                if (newProgress > 0) {
                    progress = newProgress / 100.0
                }
                sendEvent("onProgress", mapOf("progress" to progress))
                super.onProgressChanged(view, newProgress)
            }
        }
    }

    init {
        methodChannel.setMethodCallHandler(::onMethodCall)
        installFrameBridge()
        params?.get("url")?.toString()?.let {
            webView.loadUrl(it, extraHeaders)
        }
    }

    /**
     * 向所有 frame 注入 document-start 脚本。
     *
     * 跨域 iframe 的内容无法被顶层页面直接读取，这里让每个 frame 自己监听
     * 收集消息，把本 frame 的 HTML 通过 postMessage 汇总到顶层页面。
     */
    private fun installFrameBridge() {
        if (!WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT)) {
            Log.w(
                "FlutterWebView",
                "DOCUMENT_START_SCRIPT is not supported; cross-origin iframe collection disabled"
            )
            return
        }

        val script = """
            (function() {
              if (window.__scheduFrameBridgeInstalled) return;
              window.__scheduFrameBridgeInstalled = true;
              var TOKEN = '$frameBridgeToken';
              if (!window.__scheduFrameId) {
                window.__scheduFrameId = Math.random().toString(36).slice(2) + Date.now().toString(36);
              }
              window.addEventListener('message', function(event) {
                var data = event.data;
                if (!data || data.__schedu !== TOKEN || data.type !== 'collect') return;
                // 递归转发给子 frame，嵌套 iframe 也能收到收集请求
                for (var i = 0; i < window.frames.length; i++) {
                  try { window.frames[i].postMessage(data, '*'); } catch (e) {}
                }
                var html = '';
                try {
                  html = document.documentElement ? document.documentElement.outerHTML : '';
                } catch (e) {
                  html = '';
                }
                if (!html) return;
                var isTop = false;
                try { isTop = window === window.top; } catch (e) {}
                var url = '';
                try { url = location.href; } catch (e) {}
                var payload = {
                  __schedu: TOKEN,
                  type: 'frame-html',
                  id: data.id,
                  frameId: window.__scheduFrameId,
                  isTop: isTop,
                  url: url,
                  title: document.title || '',
                  html: html
                };
                try {
                  var target = window.top || window.parent || window;
                  target.postMessage(payload, '*');
                } catch (e) {}
              }, true);
            })();
        """.trimIndent()

        try {
            frameScriptHandler = WebViewCompat.addDocumentStartJavaScript(
                webView,
                script,
                setOf("*")
            )
        } catch (e: Exception) {
            Log.w("FlutterWebView", "Failed to install document-start script", e)
            frameScriptHandler = null
        }
    }

    /**
     * 收集当前页面所有 frame（含跨域 iframe）的 HTML。
     *
     * 返回的 requestId 对应顶层页面中保存的 frame 数据，后续 JS 可直接读取，
     * 避免把大段 HTML 通过 MethodChannel 再传回 Dart。
     */
    private fun collectFrameHtml(result: MethodChannel.Result) {
        if (frameScriptHandler == null) {
            result.success(null)
            return
        }

        val requestId = "req_" + UUID.randomUUID().toString().replace("-", "")
        val script = """
            (function() {
              var id = '$requestId';
              var token = '$frameBridgeToken';
              var store = window.__scheduFrameResults = window.__scheduFrameResults || {};
              var bucket = store[id] = { done: false, frames: [] };
              var frameMap = {};
              var listener = function(event) {
                var data = event.data;
                if (!data || data.__schedu !== token || data.type !== 'frame-html' || data.id !== id) return;
                var key = data.frameId || (data.url + '|' + data.html.length);
                frameMap[key] = {
                  url: data.url || '',
                  title: data.title || '',
                  html: data.html || '',
                  isTop: !!data.isTop
                };
                bucket.frames = Object.keys(frameMap).map(function(k) { return frameMap[k]; });
              };
              window.addEventListener('message', listener, true);
              var message = { __schedu: token, type: 'collect', id: id };
              try { window.postMessage(message, '*'); } catch (e) {}
              // 部分 iframe 可能在页面加载后才创建，多次补发以获取最终内容
              setTimeout(function() {
                try { window.postMessage(message, '*'); } catch (e) {}
              }, 700);
              setTimeout(function() {
                try { window.postMessage(message, '*'); } catch (e) {}
              }, 1400);
              setTimeout(function() {
                bucket.done = true;
                try { window.removeEventListener('message', listener, true); } catch (e) {}
              }, 1800);
              return id;
            })()
        """.trimIndent()

        webView.evaluateJavascript(script) {
            pollFrameCollection(requestId, 0, result)
        }
    }

    private fun pollFrameCollection(
        requestId: String,
        attempt: Int,
        result: MethodChannel.Result
    ) {
        val script = """
            (function() {
              var bucket = window.__scheduFrameResults && window.__scheduFrameResults['$requestId'];
              if (!bucket) return { found: false, done: true, count: 0 };
              return {
                found: true,
                done: !!bucket.done,
                count: bucket.frames ? bucket.frames.length : 0
              };
            })()
        """.trimIndent()

        webView.evaluateJavascript(script) { value ->
            var found = false
            var done = true
            var count = 0
            try {
                val json = JSONObject(value ?: "{}")
                found = json.optBoolean("found", false)
                done = json.optBoolean("done", true)
                count = json.optInt("count", 0)
            } catch (e: Exception) {
                found = false
                done = true
            }

            if (done || !found || attempt >= 30) {
                result.success(
                    JSONObject()
                        .put("supported", true)
                        .put("requestId", requestId)
                        .put("frameCount", count)
                        .put("found", found)
                        .toString()
                )
            } else {
                webView.postDelayed(
                    { pollFrameCollection(requestId, attempt + 1, result) },
                    100
                )
            }
        }
    }

    private fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "loadUrl" -> {
                val url = (call.arguments as? Map<*, *>)?.get("url") as? String
                if (!url.isNullOrEmpty()) {
                    webView.loadUrl(url, extraHeaders)
                }
                result.success(null)
            }

            "reload" -> {
                webView.reload()
                result.success(null)
            }

            "canGoBack" -> result.success(webView.canGoBack())
            "canGoForward" -> result.success(webView.canGoForward())

            "goBack" -> {
                webView.goBack()
                result.success(null)
            }

            "goForward" -> {
                webView.goForward()
                result.success(null)
            }

            "runJavascript" -> {
                val script = (call.arguments as? Map<*, *>)?.get("script") as? String ?: ""
                webView.evaluateJavascript(script) {
                    result.success(it)
                }
            }

            "collectFrameHtml" -> collectFrameHtml(result)

            "getTitle" -> result.success(webView.title)
            "clearLocalStorage" -> {
                webView.clearHistory()
                webView.clearCache(true)
                result.success(null)
            }

            "clearCookies" -> {
                CookieManager.getInstance().removeAllCookies { result.success(null) }
            }

            "clearCache" -> {
                // 清除历史记录、网页缓存、表单数据与本地存储
                webView.clearHistory()
                webView.clearCache(true)
                webView.clearFormData()
                WebStorage.getInstance().deleteAllData()
                // 清除 Cookie 后写入磁盘，确保登录状态被彻底移除
                CookieManager.getInstance().removeAllCookies {
                    CookieManager.getInstance().flush()
                    result.success(null)
                }
            }

            "setUserAgent" -> {
                val userAgent = (call.arguments as? Map<*, *>)?.get("userAgent") as? String
                webView.settings.userAgentString = userAgent ?: defaultUserAgent
                webView.reload()
                result.success(null)
            }
            "setDesktopMode" -> {
                val enable = (call.arguments as? Map<*, *>)?.get("enable") as? Boolean ?: false
                applyDesktopMode(enable)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun applyDesktopMode(enable: Boolean) {
        val settings = webView.settings
        if (enable) {
            settings.userAgentString = desktopUserAgent
            settings.useWideViewPort = false
            settings.setSupportZoom(true)
            webView.isHorizontalScrollBarEnabled = true
            webView.isVerticalScrollBarEnabled = true
            webView.setInitialScale(100)
        } else {
            settings.userAgentString = defaultUserAgent
            settings.useWideViewPort = true
            settings.setSupportZoom(false)
            webView.isHorizontalScrollBarEnabled = false
            webView.isVerticalScrollBarEnabled = false
            webView.setInitialScale(0)
        }
        webView.reload()
    }

    private fun sendEvent(method: String, arguments: Any?) {
        Handler(Looper.getMainLooper()).post {
            try {
                methodChannel.invokeMethod(method, arguments)
            } catch (e: Exception) {
                Log.w("FlutterWebView", "Failed to send event: $method", e)
            }
        }
    }

    override fun getView(): WebView = webView

    override fun dispose() {
        methodChannel.setMethodCallHandler(null)
        frameScriptHandler?.remove()
        frameScriptHandler = null
        // 将 Cookie 写入磁盘，确保重新进入页面时仍保持登录状态
        CookieManager.getInstance().flush()
        webView.apply {
            loadUrl("about:blank")
            stopLoading()
            webChromeClient = null
            removeAllViews()
            destroy()
        }
    }
}
