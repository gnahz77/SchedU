# JS 脚本导入功能说明

SchedU 教务导入支持两种解析方式：

- **AI智能识别**：把页面 HTML 发送给 AI 服务解析
- **JS脚本解析**：在教务系统网页中执行本地 JavaScript 脚本解析

本文档说明 JS 脚本解析模式的实现与脚本仓库约定。

## 功能流程

1. 用户进入「教务导入」页面，选择「JS脚本解析」。
2. 选择脚本来源：
   - **脚本仓库**：从官方仓库 `https://github.com/gnahz77/schedu-js` 拉取脚本索引，选择适配自己学校的脚本。
   - **URL下载**：填写直接指向 `.js` 文件的 URL 并下载。
   - **手动输入**：直接粘贴或编写脚本，可插入示例模板。
3. 配置会保存到 `SharedPreferences`，包括脚本来源、仓库地址、选中脚本、脚本内容等。
4. 点击「开始导入」后进入 WebView，用户登录教务系统并打开课表页面。
5. 点击「解析导入」，客户端先收集顶层页面及所有 iframe 的 HTML，再在网页中执行脚本入口函数 `parseSchedule()`。
6. 脚本同步返回课程数组或 `{ success, courses }` 对象。
7. 客户端校验课程字段，显示确认对话框，确认后清空现有课程并导入。

## 脚本来源

### 脚本仓库

默认仓库：

```text
https://github.com/gnahz77/schedu-js
```

客户端会：

- 请求仓库根目录的 `index.json`
- 支持三种仓库来源：
  - **默认仓库（jsDelivr 镜像加速）**：默认选项，优先使用 jsDelivr，适合国内网络
  - **默认仓库**：优先使用 `raw.githubusercontent.com`，获取最新内容
  - **自定义仓库地址**：使用其他开发者或学校维护的仓库
- 支持 GitHub 仓库地址、`/tree/<branch>` 地址、raw 地址、`index.json` 地址
- 根据当前教务系统域名与脚本的 `match` 字段自动推荐脚本
- 缓存最后一次成功加载的索引，离线时仍可展示脚本列表

仓库来源、编写规范和仓库入口统一放在「仓库设置」弹窗中，避免主界面信息过密。选择自定义仓库时会显示不可信仓库源提醒。

### URL 下载

支持任意可直接访问的 `.js` URL（raw 地址）。下载后会显示脚本长度，由 WebView 执行时再做语法/运行校验。

### 手动输入

使用内置模板即可快速开始。入口函数默认为 `parseSchedule()`，必须同步返回课程数据。

## 跨域 iframe 支持

部分教务系统会把课表放在跨域 iframe 中。受浏览器同源策略限制，顶层页面的脚本无法直接读取这些 iframe 的 `contentDocument`。

SchedU 的 WebView 会在页面加载时向**所有 frame** 注入一段 document-start 脚本。点击「解析导入」时，客户端先收集每个 frame 的 HTML，再在顶层页面执行导入脚本。因此脚本可以直接使用以下辅助函数：

| 函数 | 说明 |
| --- | --- |
| `getFrameDocuments()` | 返回所有**非顶层** frame 的 `{ url, title, html, document }` |
| `getAllDocuments()` | 返回顶层页面和所有 frame（推荐使用） |
| `getFrameHtml()` | 返回所有非顶层 frame 的 HTML 字符串 |
| `getAllHtml()` | 返回顶层页面和所有 frame 的 HTML 字符串 |

示例：

```js
function parseSchedule() {
  const courses = [];
  for (const frame of getAllDocuments()) {
    const doc = frame.document;
    // 在 frame.document 中查找课程表
    doc.querySelectorAll('.course-item').forEach((item) => {
      courses.push({
        name: item.querySelector('.name')?.textContent?.trim() || '',
        position: item.querySelector('.room')?.textContent?.trim() || '',
        teacher: item.querySelector('.teacher')?.textContent?.trim() || '',
        weeks: [1, 2, 3, 4],
        day: 1,
        sections: [1, 2]
      });
    });
  }
  return { success: true, courses };
}
```

说明：

- `getAllDocuments()` 返回的顶层项使用当前页面的实时 `document`，其余 frame 使用 `DOMParser` 解析后的文档。
- 跨域 frame 的 `document` 是离线解析的，`document.defaultView` 为 `null`；需要 frame 地址时使用 `item.url`。
- 跨域 frame 的 HTML 通过 `postMessage` 汇总到顶层页面，不会上传到 SchedU 服务器（AI 导入时发送给 AI 服务除外）。
- 收集过程约等待 1.8 秒；请确保 iframe 已加载完成后再点击「解析导入」。
- 若页面使用 Shadow DOM 或 Canvas 渲染课表，HTML 中可能不包含课程内容。
- AI 导入模式会自动对顶层页面和所有 frame 分别执行课表提取，无需额外配置。

## 脚本约定

脚本必须定义入口函数：

```js
function parseSchedule() {
  return {
    success: true,
    courses: [
      {
        name: "高等数学",
        position: "教学楼A101",
        teacher: "张老师",
        weeks: [1, 2, 3, 4],
        day: 1,
        sections: [1, 2]
      }
    ]
  };
}
```

也支持直接返回课程数组。

完整规范：

- [脚本编写规范](https://github.com/gnahz77/schedu-js/blob/main/docs/script-spec.md)
- [仓库格式说明](https://github.com/gnahz77/schedu-js/blob/main/docs/repository-format.md)

### 执行包装

客户端会把脚本包装为：

```js
(function () {
  try {
    // 脚本内容
    if (typeof parseSchedule !== "function") {
      return { success: false, error: "脚本未定义入口函数 parseSchedule()" };
    }
    var result = parseSchedule();
    if (result && typeof result.then === "function") {
      return { success: false, error: "暂不支持异步脚本" };
    }
    if (Array.isArray(result)) {
      result = { success: true, courses: result };
    }
    return result;
  } catch (e) {
    return { success: false, error: "脚本执行出错: " + e.message };
  }
})();
```

因此脚本必须：

- 同步执行，不能返回 `Promise`
- 只能访问当前网页数据
- 不读取、上传账号密码/Cookie/Token
- 不使用 `eval` / `new Function` / 远程动态代码

### 客户端容错

- `weeks` / `sections` 支持整数数组，也兼容部分数字字符串和 `1-16` 范围写法
- `day` 必须是 1~7
- 单条非法课程会被跳过
- 脚本执行超时为 30 秒
- 脚本返回 `success: false` 时会展示 `error`

## 相关文件

| 文件 | 说明 |
| --- | --- |
| `lib/model/js_import_script.dart` | 脚本元数据与仓库索引模型 |
| `lib/service/js_script_service.dart` | 仓库地址解析、索引/脚本下载、执行包装与结果解码 |
| `lib/repository/jw_import_settings.dart` | JS 脚本配置持久化 |
| `lib/bloc/jw_import/jw_import_config_*` | 配置页状态管理 |
| `lib/view/jw_import/js_script_config_widget.dart` | 脚本来源选择与配置界面 |
| `lib/view/jw_import/jw_import_webview_page.dart` | 在 WebView 中执行脚本 |
| `lib/bloc/jw_import/jw_import_webview_bloc.dart` | 脚本结果解析、确认与入库 |

脚本仓库（独立 Git 仓库）：

```text
D:\projects\other\schedu-js
```

## 安全说明

- 脚本在教务系统网页的上下文中执行，拥有与该网页相同的权限。
- 用户应只使用来源可信的脚本。
- 跨域 iframe 支持会读取页面中所有 frame 的 HTML（包括第三方 iframe），请仅在可信的教务系统页面使用。
- 脚本内容保存在本机 `SharedPreferences` 中，不会上传到 SchedU 服务器（使用仓库或 URL 下载时除外）。
- 官方脚本仓库的脚本由社区贡献，使用前请自行判断可信度。
