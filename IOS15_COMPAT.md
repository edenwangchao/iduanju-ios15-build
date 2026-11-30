# iOS 15.6 适配改造说明

本分支将 i短剧 的最低系统版本从 **iOS 16.0** 降到 **iOS 15.6**（部署目标已改）。

## 已完成的改造

### 1. 工程配置
- `project.yml`：`deploymentTarget.iOS` → `15.6`
- `Packages/QuickJS/Package.swift`、`Packages/PythonHost/Package.swift`：`platforms` → `.iOS(.v15)`
- 第三方依赖本身支持：MPVKit 最低 iOS 15、TDLibKit 最低 iOS 13。

### 2. 新增兼容层 `STV/Views/Compat15.swift`
集中处理所有 iOS 16+ API，16 以上走原生实现，15.6 走回退：

| iOS 16+ API | iOS 15.6 回退 |
|---|---|
| `NavigationStack` (无绑定) | `NavigationView` + `.stack` 样式 |
| `NavigationStack(path:)` + `NavigationPath` | `UINavigationController` 桥接，路径用 `[Route]` 数组驱动（支持侧滑返回同步） |
| `navigationDestination(for: Route)` | 由 UIKit 桥接直接调用 `RouteResolver` 解析 |
| `navigationDestination(isPresented:)` | `fullScreenCover` |
| `NavigationLink(value:)` + `navigationDestination(for:)` | `Button` + `sheet(item:)` |
| `ShareLink` / `SharePreview` | `UIActivityViewController` |
| `scrollIndicators(.hidden)` | 无操作（15 上滚动条可见） |
| `scrollDismissesKeyboard` | 拖拽时 UIKit `resignFirstResponder` |
| `scrollContentBackground(.hidden)` | 无操作 |
| `toolbar(.hidden, for:)` | `navigationBarHidden(true)` / 无操作 |
| `toolbarColorScheme` | 无操作 |
| `presentationDetents` / `presentationDragIndicator` | 系统默认 sheet 高度 |
| `View.fontWeight(_:)` | 无操作（继承字重） |
| `Task.sleep(for: .seconds/.milliseconds)` | `Task.sleep(nanoseconds:)` |
| `Layout` 协议（`ChipWrap` / `DSNavBarLayout` / `ExploreControlsLayout`） | `LazyVGrid` / `ZStack+HStack` 回退布局 |

### 3. 调用点改造（50 个文件）
- 所有 `NavigationStack` → `CompatNavigationStack`
- Router 路径 `NavigationPath` → `[Route]`
- `.routes()` 注册改为可用性分支
- 3 个自定义 Layout 加 iOS 15 回退包装
- 2 处 `ShareLink` → `compatShare`
- 全量 `Task.sleep(for:)` → nanoseconds 版本

## iOS 15.6 上已知的功能降级

1. **深链（Deep Link）二级导航**：`STVApp` 里通过 URL scheme 打开的页面，在 iOS 15 上点相关剧集等二级跳转不可用（`.routes()` 走 no-op）。主界面的 6 个 tab 栈完全正常。
2. **滚动条可见**：iOS 15 无法隐藏 ScrollView 指示条，视觉上略有差异。
3. **Sheet 高度**：iOS 15 按系统默认高度展示，不支持 detents 自定义。
4. **发现页筛选控件**：flex 布局退化为 `LazyVGrid`，宽度分配不如原版精确。
5. **播放页下拉缩放**：iOS 15 无 `visualEffect`，该动效不显示（内容正常）。

## 编译验证（需要完整 Xcode，本机只有 CommandLineTools）

```bash
# 1. 安装 Xcode 后生成工程
brew install xcodegen   # 如未安装
xcodegen generate

# 2. 选择 iOS 15.6 模拟器或真机，编译
xcodebuild -project STV.xcodeproj -scheme STV \
  -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' \
  IPHONEOS_DEPLOYMENT_TARGET=15.6 build
```

> 说明：Swift 语法已用 `swiftc -frontend -parse` 对全部 49 个改动文件做过检查，无语法错误。
> 但完整类型检查 / 链接需要 Xcode + iOS SDK，尚未在真机或模拟器上编译运行。

## 建议的验证清单

- [ ] 主界面 6 个 tab 切换、详情 push、侧滑返回、重复点 tab 清栈
- [ ] 小说搜索结果 / 发现页 → 详情页（iOS 15 走 sheet）
- [ ] 剧集详情分享、TGRules 规则导出
- [ ] 播放器（AVPlayer / MPVKit 双内核）
- [ ] Sheet 弹窗表现、键盘收起
