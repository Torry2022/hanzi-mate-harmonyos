# 识伴鸿蒙手机版

识伴面向希望从日常生活中学认汉字的中老年人。遇到不认识的窗口牌、包装说明、社区通知或取件消息，可以拍照点读：点一行听一句，也可以选定首尾两行，连续听完一段。想记住其中的字词，就存进自己的字词本，以后再听、再练。家人也可以帮忙录入常用字词和姓名，这些手动条目只用于查找和听读，不自动变成练习题。

照片识读、朗读和字词本都在本机处理，不上传照片，也不把整份生活材料存作历史记录。字词本只保存用户主动留下的字词、备注和练习记录，不保存照片、原文全文、录音或文件地址。整段解释依赖通过 MNN 运行的端侧语言模型；没有配置模型时，仍可听原文、查已有词义。

## 打开和构建

首次克隆后，在 `app` 目录将 `build-profile.example.json5` 复制为 `build-profile.json5`。已有本机配置则保留，不要覆盖。用 DevEco Studio 打开这个目录。工程兼容 HarmonyOS API 24，当前使用 API 26 SDK 编译。同步依赖后即可在 IDE 中构建；若在命令行操作，在本目录运行：

```sh
ohpm install
hvigorw --mode module -p product=default -p module=entry@default assembleHap
```

HAP 输出到 `entry/build/default/outputs/default/`。在真机上运行前，请为包名 `org.hanzimate.reader` 配置调试签名。照片识读需要设备支持鸿蒙 Core Vision Kit；不支持的设备可以从内置示例文字开始试读。

如需构建带整段解释的版本，先用[模型准备脚本](tools/prepare-local-model.ps1)导入完整的 MNN 模型目录、配套头文件和鸿蒙原生库。权重与原生库不随 Git 仓库分发。
