# 识伴 · 鸿蒙手机版（开发中）

用 DevEco Studio 打开本目录。首页按手机竖屏单列设计：读生活文字、我的字词本、复习字词。MatePad 是可选测试设备，没有平板或 PC 专属界面。读照片时，点一行试听，选首末行连续读；解释和学词由用户主动进入。在本机保存词条，不把当次私人照片或 OCR 全文记为识读历史。应用没有网络权限。

本机使用 DevEco 自带 API 26 编译，兼容版本暂定 API 24。使用工具链的 `ohpm install` 后，在本目录运行 `hvigorw --mode module -p product=default -p module=entry@default assembleHap`，未签名包输出在 `entry/build/default/outputs/default/`。已用手机模拟器安装，未配置真机签名。逻辑测试：`node --experimental-strip-types --test tests/*.test.mjs`。已启动手机模拟器时，使用 `py -X utf8 tests/phone-smoke.py <回环地址:端口>` 走查保存、强制退出后找回以及进入复习。该脚本不接受 USB 设备。

## 本地解释的构建输入

工程保留无模型时的退路：本地解释不可用时仍能听原文、查已有词义。**要验证端侧解释，必须先准备模型包和目标 ABI 的库**。本轮按 MNN 3.6.1（源码版本 f0b6105c）和 CPU 路线接入。在构建前运行 `tools/prepare-local-model.ps1 -MnnSource <MNN源码> -Arm64Library <鸿蒙arm64库> -EmulatorLibrary <鸿蒙x86_64库> -ModelDir <完整模型目录>`，再执行上述构建；本轮用过 MNN-Pocket-0.3B INT4 和 Qwen3-0.6B MNN 转换包，不支持仅给一个权重文件。两个库都需用同版源码开启 LLM、低内存与 Transformer fuse；模拟器用鸿蒙 x86_64 库，不是 Windows 库。脚本复制库、头文件、模型说明和许可，将模型切块打包，不联网、不安装。大文件和模型解包副本不提交 Git。首次解释才解包；词条释义是自编材料，与模型输出分开显示。冒烟脚本的 `--explain` 从两份不同的示例告示实际发起推理；`--ocr` 从示例 PNG 实际调用 OCR、在原图点选，并比对两行内容。返回预写释义或只显示照片都不会被相应测试算作通过。

## 第一轮验收

JPEG 方向测试不需要相册权限或 OCR。手机模拟器安装本工程普通包和 `entry_test` 测试包后，运行 `hdc -t 127.0.0.1:15568 shell aa test -b org.hanzimate.reader -m entry_test -s unittest OpenHarmonyTestRunner -s class PhotoOrientation -w 120`（换成自己的模拟器端口）。以 `PHOTO_ORIENTATION 10/10` 和测试结果码 0 为通过，不以 hdc 命令退出为准。

1. [失物招领与旁边的海报](tests/fixtures/lost-and-found.png)是自编的对照图，不是现场照片。先单点“请失主到门卫室认领。”，再选正文两行。高亮和语音应对应同一范围，不得带出“周六上午九点”。两栏端点不能拼成一句。如果 OCR 本身认错了，记录真实结果，不用预期文本替代。
2. 正在读时点另一行、停止、换图或返回，听上一段是否真正停下。取消选图应回到原处。用无字照片检查能否重新选图。再用真实单栏和横竖旋转照片核对字框与命中，不留存私人材料。
3. 当前实现以同一张解码后的 PixelMap 显示和识别；按屏幕容器换算缩放和留白。选段面向横排同栏，不等于自动恢复任意段落。样例图、固定讲解、程序匹配、语音识别和模型推理是不同路径，应分别验收；不能用预写文本冒充 OCR 或生成结果。
