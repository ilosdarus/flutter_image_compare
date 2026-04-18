import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:exif/exif.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:image/image.dart' as img;
import 'package:extended_image/extended_image.dart';
import 'package:image_picker/image_picker.dart';
import 'package:saver_gallery/saver_gallery.dart';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:provider/provider.dart';
import 'theme/theme_manager.dart';
import 'theme/app_theme.dart';

// 新功能模块
import 'features/exif_editor.dart';
import 'features/xhs_wide_crop.dart';
import 'features/color_sampler_enhanced.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  late final ThemeManager _themeManager;

  @override
  void initState() {
    super.initState();
    _themeManager = ThemeManager();
  }

  @override
  void dispose() {
    _themeManager.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => _themeManager,
      child: Consumer<ThemeManager>(
        builder: (context, themeManager, child) {
          final systemBrightness = MediaQuery.platformBrightnessOf(context);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            themeManager.updateSystemBrightness(systemBrightness);
          });
          
          return MaterialApp(
            debugShowCheckedModeBanner: false,
            title: '全能图片比对',
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: themeManager.currentTheme.brightness == Brightness.dark
                ? ThemeMode.dark
                : ThemeMode.light,
            home: const HomePage(),
          );
        },
      ),
    );
  }
}

/// 判断是否是Pad/大屏
bool isTablet(BuildContext context) {
  final shortestSide = MediaQuery.of(context).size.shortestSide;
  return shortestSide >= 600; // 通常认为大于600dp为Pad
}

/// 首页：功能列表
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  static const List<Map<String, String>> _features = [
    {
      'icon': '🖼️',
      'title': '图片比对',
      'desc': '提供智能比对、分栏比对、显隐比对等多种图像对比方式'
    },
    {
      'icon': '🎨',
      'title': '颜色取样器',
      'desc': '取样图片颜色，并查看HEX/RGB值'
    },
    {
      'icon': '📸',
      'title': 'EXIF查看',
      'desc': '读取并展示图片的EXIF元数据'
    },
    {
      'icon': '⚙️',
      'title': '关于',
      'desc': '查看应用介绍与版本信息'
    },
    {
      'icon': '💧',
      'title': '图片盲水印',
      'desc': '演示为图片添加可移动文字水印'
    },
    {
      'icon': '🌀',
      'title': 'GIF提取',
      'desc': '提取GIF动图帧并逐帧预览'
    },
    {
      'icon': '🔲',
      'title': '图片圆角化',
      'desc': '将图片生成指定圆角示例'
    },
    {
      'icon': '✂️',
      'title': '小红书3:4切图',
      'desc': '一键生成小红书推荐的3:4比例裁剪'
    },
    {
      'icon': '🧵',
      'title': '小红书自适应宽图切多张连续3:4竖图',
      'desc': '将宽图自动分割为多张连续3:4竖图'
    },
    {
      'icon': '🎨',
      'title': '颜色取样器（增强版）',
      'desc': '支持滑动取色、精准微调、多格式显示、颜色锁定'
    },
    {
      'icon': '📝',
      'title': 'EXIF编辑器',
      'desc': '查看和编辑图片EXIF信息，支持简略/详细模式和搜索'
    },
    {
      'icon': '📐',
      'title': '小红书宽图裁切',
      'desc': '智能分区裁切宽图为3:4竖图，支持裁切偏移和填充'
    },
  ];

  static const String _agreementKey = 'user_agreement_accepted';

  @override
  void initState() {
    super.initState();
    _checkAgreementStatus();
  }

  Future<void> _checkAgreementStatus() async {
    final prefs = await SharedPreferences.getInstance();
    final bool accepted = prefs.getBool(_agreementKey) ?? false;
    if (!accepted && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _showAgreementDialog();
      });
    }
  }

  Future<void> _showAgreementDialog() async {
    if (!mounted) {
      return;
    }

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);
        return WillPopScope(
          onWillPop: () async => false,
          child: AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: const Text('用户协议与隐私声明'),
            content: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('感谢使用全能图片比对。在继续使用前，请仔细阅读《用户协议》和《隐私声明》。'),
                  const SizedBox(height: 16),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildAgreementBullet(dialogContext, '我们仅在本地处理你选择的图片，不会上传至服务器。'),
                        _buildAgreementBullet(dialogContext, '你可随时在“关于”页面查看用户协议与隐私声明。'),
                        _buildAgreementBullet(dialogContext, '同意条款后即可体验图片比对、取样和 EXIF 等功能。'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () {
                          Navigator.of(dialogContext).push(
                            MaterialPageRoute(builder: (_) => const UserAgreementPage()),
                          );
                        },
                        icon: const Icon(Icons.article_outlined),
                        label: const Text('查看用户协议'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () {
                          Navigator.of(dialogContext).push(
                            MaterialPageRoute(builder: (_) => const PrivacyPolicyPage()),
                          );
                        },
                        icon: const Icon(Icons.privacy_tip_outlined),
                        label: const Text('查看隐私声明'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Text('点击“同意并继续”表示你已阅读并同意上述条款。'),
                ],
              ),
            ),
            actionsPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            actions: [
              TextButton(
                style: TextButton.styleFrom(foregroundColor: theme.colorScheme.error),
                onPressed: () {
                  SystemNavigator.pop();
                },
                child: const Text('不同意并退出'),
              ),
              ElevatedButton(
                onPressed: () async {
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.setBool(_agreementKey, true);
                  if (mounted) {
                    Navigator.of(dialogContext).pop();
                  }
                },
                style: ElevatedButton.styleFrom(minimumSize: const Size(140, 44)),
                child: const Text('同意并继续'),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildAgreementBullet(BuildContext context, String text) {
    final Color color = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.check_circle_outline, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool tablet = isTablet(context);
    final themeManager = Provider.of<ThemeManager>(context, listen: false);

    return Scaffold(
      appBar: AppBar(
        title: const Text('全能图片比对'),
      ),
      body: tablet
          ? GridView.count(
              crossAxisCount: 2,
              padding: const EdgeInsets.all(12),
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 2.6,
              children: _features.map((item) {
                return _buildFeatureCard(context, item);
              }).toList(),
            )
          : ListView.builder(
              itemCount: _features.length,
              itemBuilder: (context, index) {
                final item = _features[index];
                return ListTile(
                  leading: Text(item['icon']!, style: const TextStyle(fontSize: 28)),
                  title: Text(item['title']!),
                  subtitle: Text(item['desc']!),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    if (item['title'] == '图片比对') {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const ImageComparePage()),
                      );
                    } else if (item['title'] == '颜色取样器') {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const ColorSamplerPage()),
                      );
                    } else if (item['title'] == 'EXIF查看') {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const ExifViewerPage()),
                      );
                    } else if (item['title'] == '关于') {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const AboutPage()),
                      );
                    } else if (item['title'] == '图片盲水印') {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const WatermarkDemoPage()),
                      );
                    } else if (item['title'] == 'GIF提取') {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const GifExtractorPage()),
                      );
                    } else if (item['title'] == '图片圆角化') {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const RoundedCornerPage()),
                      );
                    } else if (item['title'] == '小红书3:4切图') {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const XhsCropPage()),
                      );
                    } else if (item['title'] == '小红书自适应宽图切多张连续3:4竖图') {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const XhsAdaptiveCropPage()),
                      );
                    } else if (item['title'] == '颜色取样器（增强版）') {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const ColorSamplerEnhancedPage()),
                      );
                    } else if (item['title'] == 'EXIF编辑器') {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const ExifEditorPage()),
                      );
                    } else if (item['title'] == '小红书宽图裁切') {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const XhsWideCropPage()),
                      );
                    }
                  },
                );
              },
            ),
    );
  }

  Widget _buildFeatureCard(BuildContext context, Map<String, String> item) {
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: () {
        if (item['title'] == '图片比对') {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ImageComparePage()),
          );
        } else if (item['title'] == '颜色取样器') {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ColorSamplerPage()),
          );
        } else if (item['title'] == 'EXIF查看') {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ExifViewerPage()),
          );
        } else if (item['title'] == '关于') {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const AboutPage()),
          );
        } else if (item['title'] == '图片盲水印') {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const WatermarkDemoPage()),
          );
        } else if (item['title'] == 'GIF提取') {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const GifExtractorPage()),
          );
        } else if (item['title'] == '图片圆角化') {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const RoundedCornerPage()),
          );
        } else if (item['title'] == '小红书3:4切图') {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const XhsCropPage()),
          );
        } else if (item['title'] == '小红书自适应宽图切多张连续3:4竖图') {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const XhsAdaptiveCropPage()),
          );
        } else if (item['title'] == '颜色取样器（增强版）') {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ColorSamplerEnhancedPage()),
          );
        } else if (item['title'] == 'EXIF编辑器') {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ExifEditorPage()),
          );
        } else if (item['title'] == '小红书宽图裁切') {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const XhsWideCropPage()),
          );
        }
      },
      child: Card(
        elevation: 4,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Text(item['icon']!, style: const TextStyle(fontSize: 32)),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item['title']!,
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text(item['desc']!, style: TextStyle(color: theme.textTheme.bodyLarge?.color?.withOpacity(0.7))),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}

class UserAgreementPage extends StatelessWidget {
  const UserAgreementPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('用户协议')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: const [
          Text(
            '''《全能图片比对 用户协议》

版本：1.0
更新日期：2025年10月6日

欢迎使用「全能图片比对」（以下简称“本应用”）。
在使用本应用前，请您仔细阅读并充分理解本《用户协议》（以下简称“本协议”）。
当您下载安装、启动或使用本应用时，即视为您已阅读、理解并同意本协议的全部内容。

一、应用功能说明

本应用是一款本地图片比对工具，用于帮助用户快速对比两张图片的差异。

所有图片处理、分析及显示均在用户本地设备中完成，本应用不需要联网，亦不会上传、存储或分享任何图片数据。

用户可通过系统文件选择器或相册选择图片，本应用仅在用户主动授权的情况下访问所选文件。

二、用户使用须知

您应保证在使用本应用过程中，遵守相关法律法规，不得利用本应用进行任何违法、侵权或不当行为，包括但不限于：

上传、传播或比对含有违法内容的图片；

对他人隐私、肖像权、知识产权等造成侵害；

反编译、破解或以其他方式修改本应用。

您理解并同意，本应用仅作为图片比对工具提供服务，对用户输入的图片内容不承担审核义务或责任。

本应用不具备网络通信功能，也不会对图片进行云端存储、识别或分析。

三、知识产权声明

本应用的界面设计、功能逻辑、名称及相关资料的著作权、商标权及其他知识产权，均归开发者所有。

未经开发者书面许可，任何个人或组织不得擅自复制、修改、分发或用于商业用途。

四、免责声明

本应用以“现状”提供，不保证完全无错误或永远可用。

由于用户操作不当、设备兼容性、系统故障等原因造成的数据损失或异常结果，开发者不承担任何责任。

用户应自行对所比对图片的合法性及来源负责，本应用不对用户使用行为产生的任何法律后果承担责任。

五、协议的修改与更新

开发者有权根据需要修改本协议内容，并通过更新版本的方式发布。

新协议发布后，将替代旧版本。本应用不会主动推送更新内容，用户可在更新应用时查看新版协议。

六、适用法律与争议解决

本协议的订立、执行与解释均适用中华人民共和国法律。

因本协议引起的任何争议，双方应首先友好协商解决；协商不成的，任何一方可向开发者所在地人民法院提起诉讼。

七、其他

如果本协议的任何条款被认定为无效或不可执行，该条款应在必要的最小范围内被限制或删除，其余条款仍保持完全有效。

本协议的最终解释权归开发者所有。

开发者：全能图片比对团队
发布日期：2025年10月6日''',
            style: TextStyle(fontSize: 16),
          )
        ],
      ),
    );
  }
}

class PrivacyPolicyPage extends StatelessWidget {
  const PrivacyPolicyPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('隐私声明')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: const [
          Text(
            '''《全能图片比对 隐私声明》

版本：1.0
更新日期：2025年10月6日

本隐私声明旨在向您说明「全能图片比对」（以下简称“本应用”）在使用过程中如何处理您的信息。
我们非常重视您的隐私与数据安全。本应用在设计时即以**“完全离线、本地处理、不上传任何数据”**为原则。
请您在使用前仔细阅读并理解本声明内容。

一、信息收集情况

本应用不会收集、存储、传输或分享任何用户的个人信息或图片数据。

二、数据使用与存储

所有图片比对操作均在用户本地设备中完成；

应用不会将图片或结果上传至服务器；

用户可在操作完成后手动删除图片文件，本应用不会保存副本；

本应用无任何后台进程、日志系统或远程通信功能。

三、权限说明

为实现基本功能，本应用可能请求以下权限：

权限名称：访问相册 / 文件读写权限	使用目的：用户主动选择图片用于比对	是否必须：是

本权限仅在您主动选择图片时触发。应用不会在后台或未经许可的情况下访问您的相册或文件。

四、第三方服务说明

本应用未集成任何第三方 SDK、广告服务或统计分析工具。
因此，不存在任何第三方向本应用收集或传输用户数据的情况。

五、信息安全

由于本应用完全离线运行，不存在网络传输环节，因此您的数据安全完全由本地设备保障。
建议您：

谨慎选择图片来源，避免包含敏感个人信息；

妥善保护设备安全，防止设备遗失或被他人使用。

六、未成年人保护

本应用不针对未成年人提供特定服务，也不会主动收集未成年人的任何信息。
若您为未成年人，请在监护人指导下使用本应用。

七、隐私声明的更新

我们可能会根据法律法规或应用功能的变化更新本隐私声明。
更新后的声明将在应用或发布页面中公示。
如本声明有重大变更，我们会在显著位置提示您重新阅读。

开发者：全能图片比对团队
发布日期：2025年10月6日''',
            style: TextStyle(fontSize: 16),
          ),
        ],
      ),
    );
  }
}

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  static const String _appName = '全能图片比对';
  static const String _version = '1.0.0+1';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('关于')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          color: theme.primaryColor.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Center(child: Image.asset(
                            'assets/images/app_icon.png',
                            width: 64,
                            height: 64,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: const [
                            Text(
                              _appName,
                              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                            ),
                            SizedBox(height: 6),
                            Text('版本 $_version'),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    '''「全能图片比对」是一款专业而易用的图片对比工具，帮助你精准找出两张图片之间的差异。应用支持多种比对方式，还提供像素取色与EXIF 信息查看等实用功能。所有操作均在本地完成，无需联网，安全可靠，适合设计师、摄影师及开发者使用。''',
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: const [
                      Chip(label: Text('智能比对')),
                      Chip(label: Text('分栏对比')),
                      Chip(label: Text('滑动对比')),
                      Chip(label: Text('颜色取样')),
                      Chip(label: Text('EXIF 元数据')),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.info_outline),
                  title: const Text('版本说明'),
                  subtitle: const Text('当前为1.0.0版本。'),
                ),
                // const Divider(height: 1),
                // ListTile(
                //   leading: const Icon(Icons.email_outlined),
                //   title: const Text('反馈邮箱'),
                //   subtitle: const Text(_email),
                //   trailing: TextButton(
                //     onPressed: () => _copyToClipboard(context, _email),
                //     child: const Text('复制'),
                //   ),
                // ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.article_outlined),
                  title: const Text('用户协议'),
                  subtitle: const Text('阅读使用条款与权责说明'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const UserAgreementPage()),
                    );
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.privacy_tip_outlined),
                  title: const Text('隐私声明'),
                  subtitle: const Text('了解数据收集与使用方式'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const PrivacyPolicyPage()),
                    );
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: const Text('开源许可'),
                  subtitle: const Text('查看 Flutter 及所用三方库的许可信息'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    showLicensePage(
                      context: context,
                      applicationName: _appName,
                      applicationVersion: _version,
                      applicationLegalese: '© 2025 June',
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text(
                    '技术栈',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 12),
                  Text('''· Flutter 3.x 框架
· image / image_picker / exif 等图像处理与元数据解析库
· Isolate 并行任务处理确保比对性能'''),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ColorSamplerPage extends StatefulWidget {
  const ColorSamplerPage({super.key});

  @override
  State<ColorSamplerPage> createState() => _ColorSamplerPageState();
}

class _ColorSamplerPageState extends State<ColorSamplerPage> {
  final ImagePicker _picker = ImagePicker();
  Uint8List? _imageBytes;
  Color? _currentColor;
  Offset? _tapPixel;
  Offset? _tapDisplayOffset;
  bool _loading = false;
  int? _imageWidth;
  int? _imageHeight;
  Uint8List? _pixelRgba;

  Future<void> _pickImage() async {
    final picked = await _picker.pickImage(source: ImageSource.gallery);
    if (picked == null) {
      return;
    }

    setState(() {
      _loading = true;
    });

    final bytes = await picked.readAsBytes();
    try {
      final Map<String, dynamic> result = await compute(_decodeImageForSampler, bytes);
      if (!mounted) return;
      setState(() {
        _imageBytes = bytes;
        _imageWidth = result['width'] as int;
        _imageHeight = result['height'] as int;
        _pixelRgba = result['pixels'] as Uint8List;
        _currentColor = null;
        _tapPixel = null;
        _tapDisplayOffset = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _imageBytes = null;
        _imageWidth = null;
        _imageHeight = null;
        _pixelRgba = null;
        _currentColor = null;
        _tapPixel = null;
        _tapDisplayOffset = null;
        _loading = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('解析图片失败，请更换图片后重试')),
      );
    }
  }

  void _handleTap(Offset localPosition, Size containerSize) {
    if (_pixelRgba == null || _imageWidth == null || _imageHeight == null) {
      return;
    }

    final double imageWidth = _imageWidth!.toDouble();
    final double imageHeight = _imageHeight!.toDouble();

    if (imageWidth == 0 || imageHeight == 0 || containerSize.width == 0 || containerSize.height == 0) {
      return;
    }

    final double scale = min(containerSize.width / imageWidth, containerSize.height / imageHeight);
    final double displayWidth = imageWidth * scale;
    final double displayHeight = imageHeight * scale;
    final double offsetX = (containerSize.width - displayWidth) / 2;
    final double offsetY = (containerSize.height - displayHeight) / 2;

    final double dx = localPosition.dx - offsetX;
    final double dy = localPosition.dy - offsetY;

    if (dx < 0 || dy < 0 || dx >= displayWidth || dy >= displayHeight) {
      return;
    }

    final int pixelX = (dx / scale).floor().clamp(0, _imageWidth! - 1);
    final int pixelY = (dy / scale).floor().clamp(0, _imageHeight! - 1);

    final int baseIndex = ((pixelY * _imageWidth!) + pixelX) * 4;
    if (baseIndex + 3 >= _pixelRgba!.length) {
      return;
    }

    final int r = _pixelRgba![baseIndex];
    final int g = _pixelRgba![baseIndex + 1];
    final int b = _pixelRgba![baseIndex + 2];
    final int a = _pixelRgba![baseIndex + 3];
    final Color color = Color.fromARGB(a, r, g, b);

    setState(() {
      _currentColor = color;
      _tapPixel = Offset(pixelX.toDouble(), pixelY.toDouble());
      _tapDisplayOffset = localPosition;
    });
  }

  String _colorToHex(Color color) {
    final String r = color.red.toRadixString(16).padLeft(2, '0');
    final String g = color.green.toRadixString(16).padLeft(2, '0');
    final String b = color.blue.toRadixString(16).padLeft(2, '0');
    return '#${(r + g + b).toUpperCase()}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('颜色取样器')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _pickImage,
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('选择图片'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _imageBytes == null
                        ? null
                        : () {
                            setState(() {
                              _currentColor = null;
                              _tapPixel = null;
                              _tapDisplayOffset = null;
                            });
                          },
                    icon: const Icon(Icons.refresh),
                    label: const Text('重置取样'),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final Size boxSize = Size(constraints.maxWidth, constraints.maxHeight);
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: _loading || _pixelRgba == null
                      ? null
                      : (details) => _handleTap(details.localPosition, boxSize),
                  child: Container(
                    color: theme.colorScheme.surfaceVariant,
                    child: Stack(
                      children: [
                        Center(
                          child: _imageBytes == null
                              ? Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.touch_app,
                                        color: theme.colorScheme.onSurface.withOpacity(0.6),
                                        size: 48),
                                    const SizedBox(height: 12),
                                    Text(
                                      '请先选择图片，再点击图片取样颜色',
                                      style: TextStyle(
                                        color: theme.colorScheme.onSurface.withOpacity(0.6),
                                      ),
                                    ),
                                  ],
                                )
                              : ExtendedImage.memory(
                                  _imageBytes!,
                                  fit: BoxFit.contain,
                                ),
                        ),
                        if (_tapDisplayOffset != null && _currentColor != null)
                          Positioned(
                            left: _tapDisplayOffset!.dx - 16,
                            top: _tapDisplayOffset!.dy - 16,
                            child: Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: theme.colorScheme.onSurface,
                                  width: 2,
                                ),
                                color: _currentColor!.withOpacity(0.8),
                              ),
                            ),
                          ),
                        if (_loading)
                          Positioned.fill(
                            child: Container(
                              color: theme.colorScheme.surface.withOpacity(0.6),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  SizedBox(
                                    width: 44,
                                    height: 44,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 3,
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        theme.colorScheme.onPrimary,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  Text(
                                    '正在加载图片...',
                                    style: TextStyle(
                                      color: theme.colorScheme.onSurface,
                                      fontSize: 16,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          if (_currentColor != null)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Card(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: _currentColor,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: Theme.of(context).dividerColor),
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _colorToHex(_currentColor!),
                                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                                  ),
                                  Text('RGB(${_currentColor!.red}, ${_currentColor!.green}, ${_currentColor!.blue})'),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (_tapPixel != null) ...[
                          const SizedBox(height: 12),
                          Text('像素坐标：(${_tapPixel!.dx.toInt()}, ${_tapPixel!.dy.toInt()})'),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
class ExifViewerPage extends StatefulWidget {
  const ExifViewerPage({super.key});

  @override
  State<ExifViewerPage> createState() => _ExifViewerPageState();
}

class _ExifViewerPageState extends State<ExifViewerPage> {
  final ImagePicker _picker = ImagePicker();
  File? _selectedImage;
  Map<String, IfdTag>? _exifData;
  bool _loading = false;
  String? _error;

  Future<void> _pickImage() async {
    final picked = await _picker.pickImage(source: ImageSource.gallery);
    if (picked == null) {
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final file = File(picked.path);
      final bytes = await file.readAsBytes();
      final data = await readExifFromBytes(bytes);
      setState(() {
        _selectedImage = file;
        _exifData = data.isEmpty ? null : data;
      });
    } catch (e) {
      setState(() {
        _selectedImage = null;
        _exifData = null;
        _error = '读取EXIF失败: $e';
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final entries = _exifData?.entries.toList() ?? [];

    return Scaffold(
      appBar: AppBar(title: const Text('EXIF查看')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _loading ? null : _pickImage,
                    icon: const Icon(Icons.add_photo_alternate_outlined),
                    label: Text(_loading ? '读取中...' : '选择图片'),
                  ),
                ),
              ],
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          if (_selectedImage != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: ExtendedImage.file(
                  _selectedImage!,
                  height: 200,
                  width: double.infinity,
                  fit: BoxFit.cover,
                ),
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : entries.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _selectedImage == null ? Icons.photo_outlined : Icons.info_outline,
                              size: 48,
                              color: Theme.of(context).textTheme.bodyLarge?.color?.withOpacity(0.5),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              _selectedImage == null
                                  ? '请选择一张图片以查看 EXIF 信息'
                                  : '''未检测到可用的 EXIF 数据，可尝试选择拍摄的照片
（屏幕截图通常不包含 EXIF）''',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Theme.of(context).textTheme.bodyLarge?.color?.withOpacity(0.7)),
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemBuilder: (context, index) {
                          final entry = entries[index];
                          final value = entry.value;
                          return ListTile(
                            title: Text(entry.key),
                            subtitle: Text(value.printable),
                          );
                        },
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemCount: entries.length,
                      ),
          ),
        ],
      ),
    );
  }
}
/// 二级页：图片比对主页面
class ImageComparePage extends StatefulWidget {
  const ImageComparePage({super.key});

  @override
  State<ImageComparePage> createState() => _ImageComparePageState();
}

class _ImageComparePageState extends State<ImageComparePage> {
  File? imageA;
  File? imageB;
  final picker = ImagePicker();
  List<File>? _sampleFiles;

  Future<void> pickImage(bool isA) async {
    final pickedFiles = await picker.pickMultiImage();
    if (pickedFiles.isEmpty) {
      return;
    }

    final limited = pickedFiles.take(2).map((file) => File(file.path)).toList();

    setState(() {
      if (limited.length == 1) {
        if (isA) {
          imageA = limited.first;
        } else {
          imageB = limited.first;
        }
      } else {
        imageA = limited[0];
        imageB = limited[1];
      }
    });
  }

  final List<Map<String, dynamic>> tools = const [
    {
      'icon': Icons.auto_fix_high,
      'title': '智能比对',
      'desc': '左右展示示例，点击按钮体验智能对比',
      'mode': CompareMode.smart,
    },
    {
      'icon': Icons.view_agenda,
      'title': '分屏比对',
      'desc': '上下分屏显示，对比细节并支持放大某一侧',
      'mode': CompareMode.split,
    },
    {
      'icon': Icons.layers,
      'title': '全屏叠加',
      'desc': '两图叠加，通过透明度调节差异',
      'mode': CompareMode.fullscreen,
    },
    {
      'icon': Icons.compare,
      'title': '滑动对比',
      'desc': '拖动滑杆查看两图左右差异',
      'mode': CompareMode.slider,
    },
  ];

@override
Widget build(BuildContext context) {
  final bool tablet = isTablet(context);

  return Scaffold(
    appBar: AppBar(title: const Text('图片比对')),
    body: LayoutBuilder(
      builder: (context, constraints) {
        if (tablet) {
          // 🟦 平板模式：左右布局
          final leftWidth = constraints.maxWidth * 0.3;
          final rightWidth = constraints.maxWidth * 0.7;

          return Row(
            children: [
              // 左侧：上下两个预览图
              SizedBox(
                width: leftWidth,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      Expanded(child: _buildImageBox(true, imageA, '图片A')),
                      const SizedBox(height: 12),
                      Expanded(child: _buildImageBox(false, imageB, '图片B')),
                    ],
                  ),
                ),
              ),

              // 右侧：流式自适应卡片
              SizedBox(
                width: rightWidth,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: LayoutBuilder(
                    builder: (context, inner) {
                      const double maxCardWidth = 260; // 单卡最大宽度
                      final int crossAxisCount =
                          (inner.maxWidth / maxCardWidth).floor().clamp(1, 6);

                      return GridView.count(
                        crossAxisCount: crossAxisCount,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                        childAspectRatio: 1.2,
                        children: tools.map((tool) {
                          return _buildToolCard(context, tool);
                        }).toList(),
                      );
                    },
                  ),
                ),
              ),
            ],
          );
        } else {
          // 📱 手机模式：保持原逻辑
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(child: _buildImageBox(true, imageA, '图片A')),
                    const SizedBox(width: 12),
                    Expanded(child: _buildImageBox(false, imageB, '图片B')),
                  ],
                ),
              ),
              const Divider(),
              Expanded(
                child: GridView.count(
                  crossAxisCount: 2,
                  padding: const EdgeInsets.all(8),
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: 0.9,
                  children: tools.map((tool) {
                    return _buildToolCard(context, tool);
                  }).toList(),
                ),
              ),
            ],
          );
        }
      },
    ),
  );
}

  Widget _buildImageBox(bool isA, File? img, String label) {
    return GestureDetector(
      onTap: () => pickImage(isA),
      child: Container(
        height: 180,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          border: Border.all(color: Theme.of(context).colorScheme.primary),
          borderRadius: BorderRadius.circular(12),
        ),
        child: img == null
            ? Center(child: Text('点击选择$label'))
            : ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: ExtendedImage.file(img, fit: BoxFit.cover),
              ),
      ),
    );
  }

  Widget _buildToolCard(BuildContext context, Map<String, dynamic> tool) {
    final CompareMode mode = tool['mode'] as CompareMode;
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      elevation: 3,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _enterWithUserImages(context, mode),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(tool['icon'], size: 40, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 8),
              Text(tool['title'], style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text(tool['desc'], style: TextStyle(color: Theme.of(context).textTheme.bodyLarge?.color?.withOpacity(0.7))),
              const Spacer(),
              Align(
                alignment: Alignment.bottomRight,
                child: TextButton(
                  onPressed: () => _enterWithSamples(context, mode),
                  child: Text('查看示例', style: TextStyle(color: Theme.of(context).colorScheme.primary)),
                ),
              )
            ],
          ),
        ),
      ),
    );
  }

  void _enterWithUserImages(BuildContext context, CompareMode mode) {
    if (imageA == null || imageB == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先在上方选择两张图片')), 
      );
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CompareModePage(
          mode: mode,
          imageA: imageA,
          imageB: imageB,
        ),
      ),
    );
  }

  Future<void> _enterWithSamples(BuildContext context, CompareMode mode) async {
    try {
      final files = await _ensureSampleFiles();
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => CompareModePage(
            mode: mode,
            imageA: files[0],
            imageB: files[1],
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('加载示例图片失败: $e')),
      );
    }
  }

  Future<List<File>> _ensureSampleFiles() async {
    if (_sampleFiles != null && _sampleFiles!.length >= 2) {
      return _sampleFiles!;
    }

    const assetPaths = [
      'assets/images/1.jpg',
      'assets/images/2.jpg',
    ];

    final tempDir = Directory.systemTemp;
    final files = <File>[];

    for (var i = 0; i < assetPaths.length; i++) {
      final byteData = await rootBundle.load(assetPaths[i]);
      final file = File('${tempDir.path}/image_compare_sample_${i + 1}.jpg');
      await file.writeAsBytes(byteData.buffer.asUint8List());
      files.add(file);
    }

    _sampleFiles = files;
    return files;
  }
}
Uint8List _smartDiffIsolate(Map<String, dynamic> params) {
  final Uint8List bytesA = params['bytesA'] as Uint8List;
  final Uint8List bytesB = params['bytesB'] as Uint8List;
  final bool overlayOnTopImage = params['overlayOnTopImage'] as bool;
  final double threshold = params['threshold'] as double;
  final int maxDimension = (params['maxDimension'] as int?) ?? 1600;

  final img.Image? decodedA = img.decodeImage(bytesA);
  final img.Image? decodedB = img.decodeImage(bytesB);
  if (decodedA == null || decodedB == null) {
    throw StateError('解析图片失败，请更换图片后重试');
  }

  final img.Image baseImage = overlayOnTopImage ? decodedA : decodedB;
  final img.Image overlayImage = overlayOnTopImage ? decodedB : decodedA;

  final int minWidth = min(baseImage.width, overlayImage.width);
  final int minHeight = min(baseImage.height, overlayImage.height);

  final double scale = max(minWidth / maxDimension, minHeight / maxDimension);
  final int targetWidth = scale > 1 ? (minWidth / scale).round() : minWidth;
  final int targetHeight = scale > 1 ? (minHeight / scale).round() : minHeight;

  final img.Image baseResized = img.copyResize(
    baseImage,
    width: targetWidth,
    height: targetHeight,
    interpolation: img.Interpolation.linear,
  );
  final img.Image overlayResized = img.copyResize(
    overlayImage,
    width: targetWidth,
    height: targetHeight,
    interpolation: img.Interpolation.linear,
  );

  int sampleStep = (params['sampleStep'] as int?)?.clamp(1, 8) ?? 2;
  final int pixelCount = targetWidth * targetHeight;
  if (pixelCount > 4000000) {
    sampleStep = max(sampleStep, 6);
  } else if (pixelCount > 2000000) {
    sampleStep = max(sampleStep, 4);
  }

  for (int y = 0; y < targetHeight; y += sampleStep) {
    for (int x = 0; x < targetWidth; x += sampleStep) {
      final int p1 = baseResized.getPixel(x, y);
      final int p2 = overlayResized.getPixel(x, y);

      final lab1 = _rgbToLabIsolate(img.getRed(p1), img.getGreen(p1), img.getBlue(p1));
      final lab2 = _rgbToLabIsolate(img.getRed(p2), img.getGreen(p2), img.getBlue(p2));

      final double deltaE = _deltaE76Isolate(lab1, lab2);

      if (deltaE > threshold) {
        for (int dy = 0; dy < sampleStep && y + dy < targetHeight; dy++) {
          for (int dx = 0; dx < sampleStep && x + dx < targetWidth; dx++) {
            final int orig = baseResized.getPixel(x + dx, y + dy);
            final blended = img.getColor(
              (img.getRed(orig) * 0.4 + 255 * 0.6).toInt(),
              (img.getGreen(orig) * 0.4).toInt(),
              (img.getBlue(orig) * 0.4).toInt(),
            );
            baseResized.setPixel(x + dx, y + dy, blended);
          }
        }
      }
    }
  }

  return Uint8List.fromList(img.encodePng(baseResized));
}

List<double> _rgbToLabIsolate(int r, int g, int b) {
  double rf = r / 255;
  double gf = g / 255;
  double bf = b / 255;

  rf = rf > 0.04045 ? pow((rf + 0.055) / 1.055, 2.4).toDouble() : rf / 12.92;
  gf = gf > 0.04045 ? pow((gf + 0.055) / 1.055, 2.4).toDouble() : gf / 12.92;
  bf = bf > 0.04045 ? pow((bf + 0.055) / 1.055, 2.4).toDouble() : bf / 12.92;

  final double x = (rf * 0.4124 + gf * 0.3576 + bf * 0.1805) / 0.95047;
  final double y = (rf * 0.2126 + gf * 0.7152 + bf * 0.0722) / 1.00000;
  final double z = (rf * 0.0193 + gf * 0.1192 + bf * 0.9505) / 1.08883;

  final double fx = x > 0.008856 ? pow(x, 1 / 3).toDouble() : (7.787 * x + 16 / 116);
  final double fy = y > 0.008856 ? pow(y, 1 / 3).toDouble() : (7.787 * y + 16 / 116);
  final double fz = z > 0.008856 ? pow(z, 1 / 3).toDouble() : (7.787 * z + 16 / 116);

  final double l = 116 * fy - 16;
  final double a = 500 * (fx - fy);
  final double bValue = 200 * (fy - fz);

  return [l, a, bValue];
}

double _deltaE76Isolate(List<double> lab1, List<double> lab2) {
  return sqrt(pow(lab1[0] - lab2[0], 2) +
      pow(lab1[1] - lab2[1], 2) +
      pow(lab1[2] - lab2[2], 2));
}

Map<String, dynamic> _decodeImageForSampler(Uint8List bytes) {
  final img.Image? decoded = img.decodeImage(bytes);
  if (decoded == null) {
    throw StateError('decode failed');
  }

  final Uint8List rgba = Uint8List.fromList(decoded.getBytes(format: img.Format.rgba));
  return {
    'width': decoded.width,
    'height': decoded.height,
    'pixels': rgba,
  };
}

enum CompareMode {
  smart,
  split,
  fullscreen,
  slider,
}

class CompareModePage extends StatefulWidget {
  final CompareMode mode;
  final File? imageA;
  final File? imageB;

  const CompareModePage({
    super.key,
    required this.mode,
    this.imageA,
    this.imageB,
  });

  @override
  State<CompareModePage> createState() => _CompareModePageState();
}

class _CompareModePageState extends State<CompareModePage> {
  File? _topImage;
  File? _bottomImage;
  final ImagePicker _picker = ImagePicker();

  bool _isSwapped = false;
  double _opacity = 0.5;
  double _sliderPosition = 0.5;
  bool _isSliderSwapped = false;
  bool _isSliderVertical = false;
  bool? _splitExpandedTop;
  Uint8List? _diffBytes;
  bool _overlayOnTopImage = true;
  double _diffThreshold = 10.0;
  bool _isComputingDiff = false;

  @override
  void initState() {
    super.initState();
    _topImage = widget.imageA;
    _bottomImage = widget.imageB;
  }

  Future<void> _pickImage(bool isTop) async {
    final picked = await _picker.pickImage(source: ImageSource.gallery);
    if (picked != null) {
      setState(() {
        if (isTop) {
          _topImage = File(picked.path);
        } else {
          _bottomImage = File(picked.path);
        }
        _diffBytes = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_getModeTitle(widget.mode)),
        actions: widget.mode == CompareMode.slider
            ? [
                IconButton(
                  onPressed: () {
                    setState(() {
                      _isSliderVertical = !_isSliderVertical;
                    });
                  },
                  icon: Icon(_isSliderVertical ? Icons.swap_horiz : Icons.swap_vert),
                  tooltip: _isSliderVertical ? '切换为左右滑动' : '切换为上下滑动',
                ),
              ]
            : null,
      ),
      body: _buildModeView(),
    );
  }
  // Widget _buildSmartPickButton(bool isTop) {
  //   final File? file = isTop ? _topImage : _bottomImage;
  //   final String label = isTop ? '图片A' : '图片B';
  //   return OutlinedButton.icon(
  //     onPressed: () => _pickImage(isTop),
  //     icon: const Icon(Icons.photo_library_outlined),
  //     label: Text(file == null ? '选择$label' : '替换$label'),
  //   );
  // }

  Future<void> _computeSmartDiff() async {
    if (_topImage == null || _bottomImage == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先选择图片A和图片B')), 
      );
      return;
    }
    if (_isComputingDiff) {
      return;
    }

    setState(() {
      _isComputingDiff = true;
      _diffBytes = null;
    });

    try {
      final Uint8List bytesA = await _topImage!.readAsBytes();
      final Uint8List bytesB = await _bottomImage!.readAsBytes();


      final bool overlayOnTop = _overlayOnTopImage;



      final double threshold = _diffThreshold;
      final Uint8List diffBytes = await compute<Map<String, dynamic>, Uint8List>(
        _smartDiffIsolate,
        {
          'bytesA': bytesA,
          'bytesB': bytesB,
          'overlayOnTopImage': overlayOnTop,
          'threshold': threshold,
        },
                );

      if (!mounted) return;
      setState(() {
        _diffBytes = diffBytes;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('计算差异失败: $e')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isComputingDiff = false;
        });
      }
    }
  }

  List<double> _rgbToLab(int r, int g, int b) {
    double rf = r / 255;
    double gf = g / 255;
    double bf = b / 255;

    rf = rf > 0.04045 ? pow((rf + 0.055) / 1.055, 2.4).toDouble() : rf / 12.92;
    gf = gf > 0.04045 ? pow((gf + 0.055) / 1.055, 2.4).toDouble() : gf / 12.92;
    bf = bf > 0.04045 ? pow((bf + 0.055) / 1.055, 2.4).toDouble() : bf / 12.92;

    final double x = (rf * 0.4124 + gf * 0.3576 + bf * 0.1805) / 0.95047;
    final double y = (rf * 0.2126 + gf * 0.7152 + bf * 0.0722) / 1.00000;
    final double z = (rf * 0.0193 + gf * 0.1192 + bf * 0.9505) / 1.08883;

    final double fx = x > 0.008856 ? pow(x, 1 / 3).toDouble() : (7.787 * x + 16 / 116);
    final double fy = y > 0.008856 ? pow(y, 1 / 3).toDouble() : (7.787 * y + 16 / 116);
    final double fz = z > 0.008856 ? pow(z, 1 / 3).toDouble() : (7.787 * z + 16 / 116);

    final double l = 116 * fy - 16;
    final double a = 500 * (fx - fy);
    final double bValue = 200 * (fy - fz);

    return [l, a, bValue];
  }


  Widget _buildModeView() {
    switch (widget.mode) {
      case CompareMode.smart:
        return _buildSmartMode();
      case CompareMode.split:
        return _buildSplitMode();
      case CompareMode.fullscreen:
        return _buildFullscreenMode();
      case CompareMode.slider:
        return _buildSliderMode();
    }
  }

  Widget _buildSmartMode() {
    final theme = Theme.of(context);
    final bool hasImages = _topImage != null && _bottomImage != null;
    final File? baseImageFile = _overlayOnTopImage ? _topImage : _bottomImage;

    Widget displayContent;
    if (_diffBytes != null) {
      displayContent = ExtendedImage.memory(
        _diffBytes!,
        fit: BoxFit.contain,
        gaplessPlayback: true,
      );
    } else if (baseImageFile != null) {
      displayContent = ExtendedImage.file(
        baseImageFile,
        fit: BoxFit.contain,
      );
    } else {
      displayContent = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.photo_library_outlined,
              size: 48, color: theme.colorScheme.onSurface.withOpacity(0.7)),
          const SizedBox(height: 12),
          Text(
            '请先选择图片A和图片B，然后点击“计算差异”',
            style: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.7)),
            textAlign: TextAlign.center,
          ),
        ],
      );
    }
    if (_isComputingDiff && hasImages) {
      displayContent = ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
        child: Opacity(
          opacity: 0.5,
          child: displayContent,
        ),
      );
    }

    return Column(
      children: [
        // Padding(
        //   padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
        //   child: Row(
        //     children: [
        //       Expanded(child: _buildSmartPickButton(true)),
        //       const SizedBox(width: 12),
        //       Expanded(child: _buildSmartPickButton(false)),
        //     ],
        //   ),
        // ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Container(
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(12),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Container(color: theme.colorScheme.surfaceVariant),
                    Center(child: displayContent),
                    if (_isComputingDiff)
                      AnimatedOpacity(
                        opacity: _isComputingDiff ? 1.0 : 0.0,
                        duration: const Duration(milliseconds: 200),
                        child: Container(
                          color: theme.colorScheme.surface.withOpacity(0.6),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              SizedBox(
                                width: 44,
                                height: 44,
                                child: CircularProgressIndicator(
                                  strokeWidth: 3,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    theme.colorScheme.onPrimary,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                '正在智能分析...',
                                style: TextStyle(
                                  color: theme.colorScheme.onSurface,
                                  fontSize: 16,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    // if (hasImages)
                    //   Positioned(
                    //     top: 12,
                    //     left: 12,
                    //     child: Container(
                    //       padding: const EdgeInsets.symmetric(
                    //         horizontal: 12,
                    //         vertical: 6,
                    //       ),
                    //       decoration: BoxDecoration(
                    //         color: Colors.black.withOpacity(0.6),
                    //         borderRadius: BorderRadius.circular(16),
                    //       ),
                    //       child: Text(
                    //         '当前基图: ${_overlayOnTopImage ? '图片A' : '图片B'}',
                    //         style: const TextStyle(color: Colors.white),
                    //       ),
                    //     ),
                    //   ),
                  ],
                ),
              ),
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Text('阈值: ${_diffThreshold.toStringAsFixed(0)}'),
                    Expanded(
                      child: Slider(
                        value: _diffThreshold,
                        min: 0,
                        max: 50,
                        divisions: 50,
                        label: _diffThreshold.toStringAsFixed(0),
                        onChanged: (value) {
                          setState(() {
                            _diffThreshold = value;
                          });
                        },
                        onChangeEnd: (value) {
                          if (hasImages && _diffBytes != null && !_isComputingDiff) {
                            _computeSmartDiff();
                          }
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: hasImages && !_isComputingDiff
                            ? () async {
                                setState(() {
                                  _overlayOnTopImage = !_overlayOnTopImage;
                                });
                                await _computeSmartDiff();
                              }
                            : null,
                        icon: const Icon(Icons.swap_horiz),
                        label: const Text('切换底图'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: hasImages && !_isComputingDiff ? _computeSmartDiff : null,
                        icon: _isComputingDiff
                            ? SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
                                ),
                              )
                            : const Icon(Icons.auto_fix_high),
                        label: Text(_isComputingDiff ? '计算中...' : '智能比对'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSplitMode() {
    final theme = Theme.of(context);
    File? displayTopImage = _isSwapped ? _bottomImage : _topImage;
    File? displayBottomImage = _isSwapped ? _topImage : _bottomImage;

    return LayoutBuilder(
      builder: (context, constraints) {
        final double height = constraints.maxHeight;

        final double topHeight = _splitExpandedTop == true
            ? height
            : _splitExpandedTop == null
                ? height / 2
                : 0.0;
        final double bottomHeight = _splitExpandedTop == false
            ? height
            : _splitExpandedTop == null
                ? height / 2
                : 0.0;

        return Stack(
          children: [
            AnimatedPositioned(
              duration: const Duration(milliseconds: 400),
              curve: Curves.easeInOut,
              top: _splitExpandedTop == false ? -height : 0,
              left: 0,
              right: 0,
              height: topHeight,
              child: _buildSplitImageContent(displayTopImage, true),
            ),
            AnimatedPositioned(
              duration: const Duration(milliseconds: 400),
              curve: Curves.easeInOut,
              bottom: _splitExpandedTop == true ? -height : 0,
              left: 0,
              right: 0,
              height: bottomHeight,
              child: _buildSplitImageContent(displayBottomImage, false),
            ),
            AnimatedPositioned(
              duration: const Duration(milliseconds: 400),
              curve: Curves.easeInOut,
              top: _splitExpandedTop == true
                  ? height - 90
                  : _splitExpandedTop == false
                      ? 40
                      : height / 2 - 30,
              left: 0,
              right: 0,
              child: Center(
                child: GestureDetector(
                  onTapDown: (_) {
                    setState(() {
                      _isSwapped = true;
                    });
                  },
                  onTapUp: (_) {
                    setState(() {
                      _isSwapped = false;
                    });
                  },
                  onTapCancel: () {
                    setState(() {
                      _isSwapped = false;
                    });
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.swap_vert, color: theme.colorScheme.onPrimary),
                        const SizedBox(width: 8),
                        Text(
                          '按住交换',
                          style: TextStyle(
                            color: theme.colorScheme.onPrimary,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildSplitImageContent(File? image, bool isTop) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _handleSplitAreaTap(isTop, image),
      child: Container(
        margin: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          border: Border.all(color: Theme.of(context).dividerColor, width: 2),
          borderRadius: BorderRadius.circular(12),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (image != null)
                ExtendedImage.file(
                  image,
                  fit: BoxFit.contain,
                )
              else
                Container(
                  color: Theme.of(context).colorScheme.surface,
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.add_photo_alternate,
                          size: 64,
                          color: Theme.of(context).textTheme.bodyLarge?.color?.withOpacity(0.4),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          '点击选择${isTop ? '上方' : '下方'}图片',
                          style: TextStyle(
                            color: Theme.of(context).textTheme.bodyLarge?.color?.withOpacity(0.6),
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              // Positioned(
              //   top: 12,
              //   right: 12,
              //   child: DecoratedBox(
              //     decoration: BoxDecoration(
              //       color: Colors.black45,
              //       borderRadius: BorderRadius.circular(20),
              //     ),
              //     child: IconButton(
              //       onPressed: () => _pickImage(isTop),
              //       icon: const Icon(Icons.photo_library_outlined),
              //       color: Colors.white,
              //     ),
              //   ),
              // ),
            ],
          ),
        ),
      ),
    );
  }

  void _handleSplitAreaTap(bool isTop, File? image) {
    if (image == null) {
      _pickImage(isTop);
      return;
    }

    setState(() {
      if (isTop) {
        _splitExpandedTop = _splitExpandedTop == true ? null : true;
      } else {
        _splitExpandedTop = _splitExpandedTop == false ? null : false;
      }
    });
  }

  Widget _buildFullscreenMode() {
    File? displayTopImage = _isSwapped ? _bottomImage : _topImage;
    File? displayBottomImage = _isSwapped ? _topImage : _bottomImage;

    return Column(
      children: [
        Expanded(
          child: Stack(
            children: [
              if (displayBottomImage != null)
                Positioned.fill(
                  child: ExtendedImage.file(
                    displayBottomImage,
                    fit: BoxFit.contain,
                  ),
                ),
              if (displayTopImage != null)
                Positioned.fill(
                  child: Opacity(
                    opacity: _opacity,
                    child: ExtendedImage.file(
                      displayTopImage,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              if (displayTopImage == null && displayBottomImage == null)
                const Center(
                  child: Text('请先通过上方区域选择两张图片'),
                ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Text('底图', style: TextStyle(color: Theme.of(context).textTheme.bodyLarge?.color?.withOpacity(0.6))),
              Expanded(
                child: Slider(
                  value: _opacity,
                  onChanged: (value) {
                    setState(() {
                      _opacity = value;
                    });
                  },
                  min: 0.0,
                  max: 1.0,
                ),
              ),
              Text('顶图', style: TextStyle(color: Theme.of(context).textTheme.bodyLarge?.color?.withOpacity(0.6))),
              IconButton(
                onPressed: () {
                  setState(() {
                    _isSwapped = !_isSwapped;
                  });
                },
                icon: const Icon(Icons.swap_horiz),
                tooltip: '交换图片',
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSliderMode() {
    final theme = Theme.of(context);

    File? primaryImage = _isSliderSwapped ? _bottomImage : _topImage;
    File? secondaryImage = _isSliderSwapped ? _topImage : _bottomImage;

    return Column(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final double width = constraints.maxWidth;
              final double height = constraints.maxHeight;

              return Stack(
                children: [
                  if (secondaryImage != null)
                    Positioned.fill(
                      child: ExtendedImage.file(
                        secondaryImage,
                        fit: BoxFit.contain,
                      ),
                    ),
                  if (primaryImage != null && _sliderPosition > 0)
                    Positioned.fill(
                      child: ClipRect(
                        clipper:
                            _isSliderVertical ? _TopImageClipper(_sliderPosition) : _LeftImageClipper(_sliderPosition),
                        child: ExtendedImage.file(
                          primaryImage,
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                  if (primaryImage == null && secondaryImage == null)
                    const Center(child: Text('请先通过上方区域选择两张图片')),
                  if (_isSliderVertical)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: height * _sliderPosition - 2,
                      child: Container(
                        height: 4,
                        color: theme.colorScheme.onSurface,
                        child: Center(
                          child: Container(
                            height: 4,
                            width: 60,
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                      ),
                    )
                  else
                    Positioned(
                      left: width * _sliderPosition - 2,
                      top: 0,
                      bottom: 0,
                      child: Container(
                        width: 4,
                        color: theme.colorScheme.onSurface,
                        child: Center(
                          child: Container(
                            width: 4,
                            height: 60,
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        Container(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                children: [
                  Text(_isSliderVertical ? '上方' : '左侧', style: TextStyle(color: theme.textTheme.bodyLarge?.color?.withOpacity(0.6))),
                  Expanded(
                    child: Slider(
                      value: _sliderPosition,
                      onChanged: (value) {
                        setState(() {
                          _sliderPosition = value;
                        });
                      },
                      min: 0.0,
                      max: 1.0,
                    ),
                  ),
                  Text(_isSliderVertical ? '下方' : '右侧', style: TextStyle(color: theme.textTheme.bodyLarge?.color?.withOpacity(0.6))),
                ],
              ),
              const SizedBox(height: 8),
              ElevatedButton.icon(
                onPressed: () {
                  setState(() {
                    _isSliderSwapped = !_isSliderSwapped;
                  });
                },
                icon: Icon(_isSliderVertical ? Icons.swap_vert : Icons.swap_horiz),
                label: Text(_isSliderVertical ? '交换上下' : '交换左右'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _getModeTitle(CompareMode mode) {
    switch (mode) {
      case CompareMode.split:
        return '分屏比对';
      case CompareMode.fullscreen:
        return '全屏叠加';
      case CompareMode.slider:
        return '滑动对比';
      case CompareMode.smart:
        return '智能比对';
    }
  }
}

class _LeftImageClipper extends CustomClipper<Rect> {
  final double position;

  _LeftImageClipper(this.position);

  @override
  Rect getClip(Size size) {
    return Rect.fromLTRB(0, 0, size.width * position, size.height);
  }

  @override
  bool shouldReclip(_LeftImageClipper oldClipper) {
    return oldClipper.position != position;
  }
}

class _TopImageClipper extends CustomClipper<Rect> {
  final double position;

  _TopImageClipper(this.position);

  @override
  Rect getClip(Size size) {
    return Rect.fromLTRB(0, 0, size.width, size.height * position);
  }

  @override
  bool shouldReclip(_TopImageClipper oldClipper) {
    return oldClipper.position != position;
  }
}

class WatermarkDemoPage extends StatefulWidget {
  const WatermarkDemoPage({super.key});

  @override
  State<WatermarkDemoPage> createState() => _WatermarkDemoPageState();
}

class _WatermarkDemoPageState extends State<WatermarkDemoPage> {
  final ImagePicker _picker = ImagePicker();
  Uint8List? _imageBytes;
  String _watermarkText = '全能图片比对';
  double _opacity = 0.5;
  Offset _relativePosition = const Offset(0.6, 0.8);
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: _watermarkText);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final picked = await _picker.pickImage(source: ImageSource.gallery);
    if (picked == null) {
      return;
    }
    final bytes = await picked.readAsBytes();
    setState(() {
      _imageBytes = bytes;
      _relativePosition = const Offset(0.6, 0.8);
    });
  }

  void _updatePosition(Offset delta, Size size) {
    if (size.width == 0 || size.height == 0) {
      return;
    }
    final double dx = _relativePosition.dx + delta.dx / size.width;
    final double dy = _relativePosition.dy + delta.dy / size.height;
    setState(() {
      _relativePosition = Offset(dx.clamp(0.0, 1.0), dy.clamp(0.0, 1.0));
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('图片盲水印')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _pickImage,
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('选择图片'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _controller,
                  decoration: const InputDecoration(
                    labelText: '水印文字',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (value) {
                    setState(() {
                      _watermarkText = value;
                    });
                  },
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Text('透明度 ${(_opacity * 100).round()}%'),
                    Expanded(
                      child: Slider(
                        value: _opacity,
                        onChanged: (value) {
                          setState(() {
                            _opacity = value;
                          });
                        },
                        min: 0.1,
                        max: 1.0,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final size = Size(constraints.maxWidth, constraints.maxHeight);
                  return Container(
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceVariant,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (_imageBytes == null)
                          Center(
                            child: Text(
                              '请选择图片后拖动水印位置',
                              style: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.6)),
                            ),
                          )
                        else
                          Center(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: ExtendedImage.memory(
                                _imageBytes!,
                                fit: BoxFit.contain,
                              ),
                            ),
                          ),
                        if (_imageBytes != null)
                          Align(
                            alignment: Alignment(_relativePosition.dx * 2 - 1, _relativePosition.dy * 2 - 1),
                            child: GestureDetector(
                              onPanUpdate: (details) => _updatePosition(details.delta, size),
                              child: Opacity(
                                opacity: _opacity,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: Colors.black.withOpacity(0.4),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                    child: Text(
                                      _watermarkText.isEmpty ? '示例水印' : _watermarkText,
                                      style: const TextStyle(color: Colors.white, fontSize: 18),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class GifExtractorPage extends StatefulWidget {
  const GifExtractorPage({super.key});

  @override
  State<GifExtractorPage> createState() => _GifExtractorPageState();
}

class _GifExtractorPageState extends State<GifExtractorPage> {
  final ImagePicker _picker = ImagePicker();
  File? _gifFile;
  List<Uint8List> _frames = [];
  bool _loading = false;
  String? _error;
  final Set<int> _selectedFrames = <int>{};
  bool _saving = false;

  Future<void> _pickGif() async {
    final picked = await _picker.pickImage(source: ImageSource.gallery);
    if (picked == null) {
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    final bytes = await picked.readAsBytes();
    try {
      final frames = await compute(_extractGifFrames, bytes);
      setState(() {
        _gifFile = File(picked.path);
        _frames = frames;
        _selectedFrames
          ..clear()
          ..addAll(List.generate(frames.length, (index) => index));
        _saving = false;
      });
    } catch (e) {
      setState(() {
        _gifFile = null;
        _frames = [];
        _error = '解析失败: $e';
        _selectedFrames.clear();
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('GIF提取'),
        actions: [
          if (_frames.isNotEmpty)
            IconButton(
              onPressed: _toggleSelectAll,
              tooltip: _selectedFrames.length == _frames.length ? '取消全选' : '全选',
              icon: Icon(
                _selectedFrames.length == _frames.length ? Icons.layers_clear : Icons.select_all,
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _loading ? null : _pickGif,
                    icon: const Icon(Icons.movie_filter_outlined),
                    label: Text(_loading ? '解析中...' : '选择GIF'),
                  ),
                ),
              ],
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                _error!,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          if (_gifFile != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '共提取 ${_frames.length} 帧，已选 ${_selectedFrames.length} 帧',
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _frames.isEmpty
                      ? Center(
                          child: Text(
                            '请选择GIF查看提取结果',
                            style: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.6)),
                          ),
                        )
                      : GridView.builder(
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 12,
                          ),
                          itemCount: _frames.length,
                          itemBuilder: (context, index) {
                            final bool selected = _selectedFrames.contains(index);
                            return GestureDetector(
                              onTap: () => _toggleFrame(index),
                              child: Stack(
                                children: [
                                  Positioned.fill(
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(12),
                                      child: ExtendedImage.memory(
                                        _frames[index],
                                        fit: BoxFit.cover,
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    right: 6,
                                    top: 6,
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: selected ? theme.colorScheme.primary : Colors.black45,
                                        shape: BoxShape.circle,
                                      ),
                                      padding: const EdgeInsets.all(4),
                                      child: Icon(
                                        selected ? Icons.check : Icons.radio_button_unchecked,
                                        color: Colors.white,
                                        size: 16,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
            ),
          ),
        ],
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: _frames.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: _selectedFrames.isEmpty || _saving ? null : _saveSelectedFrames,
              icon: _saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.save_alt),
              label: Text(_saving ? '保存中...' : '保存所选 ${_selectedFrames.length} 帧到相册'),
            ),
    );
  }

  void _toggleFrame(int index) {
    setState(() {
      if (_selectedFrames.contains(index)) {
        _selectedFrames.remove(index);
      } else {
        _selectedFrames.add(index);
      }
    });
  }

  void _toggleSelectAll() {
    setState(() {
      if (_selectedFrames.length == _frames.length) {
        _selectedFrames.clear();
      } else {
        _selectedFrames
          ..clear()
          ..addAll(List.generate(_frames.length, (index) => index));
      }
    });
  }

  Future<void> _saveSelectedFrames() async {
    if (_selectedFrames.isEmpty || _saving) {
      return;
    }
    setState(() {
      _saving = true;
    });
    try {
      final selectedList = _selectedFrames.toList()..sort();
      final int timestamp = DateTime.now().millisecondsSinceEpoch;
      int success = 0;
      for (final index in selectedList) {
        final saved = await _saveBytesToGallery(
          _frames[index],
          'gif_frame_${timestamp}_$index.png',
        );
        if (saved) {
          success++;
        }
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('保存完成，成功 $success/${selectedList.length} 帧')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('保存失败: $e')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }
}

class RoundedCornerPage extends StatefulWidget {
  const RoundedCornerPage({super.key});

  @override
  State<RoundedCornerPage> createState() => _RoundedCornerPageState();
}

class _RoundedCornerPageState extends State<RoundedCornerPage> {
  final ImagePicker _picker = ImagePicker();
  Uint8List? _originalBytes;
  Uint8List? _roundedBytes;
  double _radiusRatio = 0.15;
  bool _processing = false;
  String? _error;

  Future<void> _pickImage() async {
    final picked = await _picker.pickImage(source: ImageSource.gallery);
    if (picked == null) {
      return;
    }
    final bytes = await picked.readAsBytes();
    setState(() {
      _originalBytes = bytes;
      _roundedBytes = null;
      _error = null;
    });
    await _processRounded();
  }

  Future<void> _processRounded() async {
    if (_originalBytes == null) {
      return;
    }
    setState(() {
      _processing = true;
      _error = null;
    });
    try {
      final result = await compute(_roundCornersIsolate, {
        'bytes': _originalBytes!,
        'ratio': _radiusRatio,
      });
      setState(() {
        _roundedBytes = result;
      });
    } catch (e) {
      setState(() {
        _roundedBytes = null;
        _error = '处理失败: $e';
      });
    } finally {
      if (mounted) {
        setState(() {
          _processing = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('图片圆角化')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _processing ? null : _pickImage,
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('选择图片'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text('圆角比例 ${(_radiusRatio * 100).round()}%'),
                    Expanded(
                      child: Slider(
                        value: _radiusRatio,
                        min: 0.0,
                        max: 0.5,
                        onChanged: (value) {
                          setState(() {
                            _radiusRatio = value;
                          });
                        },
                        onChangeEnd: (_) => _processRounded(),
                      ),
                    ),
                  ],
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _error!,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceVariant,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Center(
                        child: _originalBytes == null
                            ? Text(
                                '原图预览',
                                style: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.6)),
                              )
                            : ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: ExtendedImage.memory(
                                  _originalBytes!,
                                  fit: BoxFit.contain,
                                ),
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceVariant,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Center(
                        child: _processing
                            ? const CircularProgressIndicator()
                            : _roundedBytes == null
                                ? Text(
                                    '圆角效果预览',
                                    style: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.6)),
                                  )
                                : ExtendedImage.memory(
                                    _roundedBytes!,
                                    fit: BoxFit.contain,
                                  ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class XhsCropPage extends StatefulWidget {
  const XhsCropPage({super.key});

  @override
  State<XhsCropPage> createState() => _XhsCropPageState();
}

class _XhsCropPageState extends State<XhsCropPage> {
  final ImagePicker _picker = ImagePicker();
  Uint8List? _sourceBytes;
  img.Image? _decodedImage;
  String? _error;
  bool _loading = false;
  bool _saving = false;
  double _scale = 1.0;
  double _minScale = 1.0;
  final double _maxScale = 8.0;
  Offset _offset = Offset.zero;
  Offset _normalizedOffset = Offset.zero;
  double _gestureStartScale = 1.0;
  Size _viewportSize = Size.zero;
  bool _pendingReset = false;

  Future<void> _pickImage() async {
    if (_loading) {
      return;
    }
    final picked = await _picker.pickImage(source: ImageSource.gallery);
    if (picked == null) {
      return;
    }
    setState(() {
      _error = null;
      _loading = true;
    });
    try {
      final bytes = await picked.readAsBytes();
      final decoded = img.decodeImage(bytes);
      if (decoded == null) {
        throw StateError('无法解析图片');
      }
      setState(() {
        _sourceBytes = bytes;
        _decodedImage = decoded;
        _pendingReset = true;
        _saving = false;
      });
    } catch (e) {
      setState(() {
        _sourceBytes = null;
        _decodedImage = null;
        _error = '加载失败: $e';
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Widget _buildCropper(Size viewport) {
    _viewportSize = viewport;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onScaleStart: _handleScaleStart,
      onScaleUpdate: (details) => _handleScaleUpdate(details, viewport),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Container(color: Colors.black),
          if (_sourceBytes != null && _decodedImage != null)
            Transform(
              transform: Matrix4.identity()
                ..translate(_offset.dx, _offset.dy)
                ..scale(_scale, _scale),
              child: SizedBox(
                width: _decodedImage!.width.toDouble(),
                height: _decodedImage!.height.toDouble(),
                child: ExtendedImage.memory(_sourceBytes!, fit: BoxFit.cover),
              ),
            ),
          IgnorePointer(
            child: Container(
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white.withOpacity(0.6), width: 1.5),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _resetView(Size viewport) {
    if (_decodedImage == null) {
      return;
    }
    _viewportSize = viewport;
    final double widthRatio = viewport.width / _decodedImage!.width;
    final double heightRatio = viewport.height / _decodedImage!.height;
    _minScale = max(widthRatio, heightRatio);
    _scale = _minScale;
    final double scaledWidth = _decodedImage!.width * _scale;
    final double scaledHeight = _decodedImage!.height * _scale;
    _offset = Offset(
      (viewport.width - scaledWidth) / 2,
      (viewport.height - scaledHeight) / 2,
    );
  }

  void _handleScaleStart(ScaleStartDetails details) {
    final RenderBox? box = context.findRenderObject() as RenderBox?;
    if (box == null) {
      return;
    }
    final Offset focalPoint = box.globalToLocal(details.focalPoint);
    _normalizedOffset = (focalPoint - _offset) / _scale;
    _gestureStartScale = _scale;
  }

  void _handleScaleUpdate(ScaleUpdateDetails details, Size viewport) {
    if (_decodedImage == null) {
      return;
    }
    final RenderBox? box = context.findRenderObject() as RenderBox?;
    if (box == null) {
      return;
    }
    final Offset focalPoint = box.globalToLocal(details.focalPoint);
    final double newScale = (_gestureStartScale * details.scale).clamp(_minScale, _maxScale);
    Offset newOffset = focalPoint - _normalizedOffset * newScale;
    newOffset = _clampOffset(newOffset, newScale, viewport);
    setState(() {
      _scale = newScale;
      _offset = newOffset;
    });
  }

  Offset _clampOffset(Offset offset, double scale, Size viewport) {
    if (_decodedImage == null) {
      return offset;
    }
    final double scaledWidth = _decodedImage!.width * scale;
    final double scaledHeight = _decodedImage!.height * scale;
    final double minX = viewport.width - scaledWidth;
    final double minY = viewport.height - scaledHeight;
    final double clampedX = minX < 0 ? offset.dx.clamp(minX, 0.0) : (viewport.width - scaledWidth) / 2;
    final double clampedY = minY < 0 ? offset.dy.clamp(minY, 0.0) : (viewport.height - scaledHeight) / 2;
    return Offset(clampedX, clampedY);
  }

  Future<void> _saveCroppedImage() async {
    if (_sourceBytes == null || _decodedImage == null || _saving) {
      return;
    }
    setState(() {
      _saving = true;
    });
    try {
      final double cropWidth = _viewportSize.width / _scale;
      final double cropHeight = _viewportSize.height / _scale;
      double left = (-_offset.dx) / _scale;
      double top = (-_offset.dy) / _scale;
      left = left.clamp(0.0, _decodedImage!.width - cropWidth);
      top = top.clamp(0.0, _decodedImage!.height - cropHeight);
      final int x = left.round();
      final int y = top.round();
      final int width = max(1, cropWidth.round());
      final int height = max(1, cropHeight.round());
      final img.Image cropped = img.copyCrop(
        _decodedImage!,
        x,
        y,
        width,
        height,
      );
      final Uint8List bytes = Uint8List.fromList(img.encodePng(cropped));
      final saved = await _saveBytesToGallery(
        bytes,
        'xhs_crop_${DateTime.now().millisecondsSinceEpoch}.png',
      );
      if (!mounted) {
        return;
      }
      if (saved) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('已保存到相册')),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('保存失败，请检查权限')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('保存失败: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('小红书3:4切图'),
        actions: [
          if (_sourceBytes != null)
            IconButton(
              onPressed: _saving ? null : _saveCroppedImage,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.save_alt),
              tooltip: '保存到相册',
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _loading ? null : _pickImage,
                    icon: const Icon(Icons.photo_library_outlined),
                    label: Text(_loading ? '读取中...' : '选择图片'),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Container(
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceVariant,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: _sourceBytes == null
                      ? Center(
                          child: Text(
                            '选择图片后可在此拖动缩放调整裁剪区域',
                            style: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.6)),
                            textAlign: TextAlign.center,
                          ),
                        )
                      : AspectRatio(
                          aspectRatio: 3 / 4,
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final size = Size(constraints.maxWidth, constraints.maxHeight);
                              if (_pendingReset && _decodedImage != null) {
                                WidgetsBinding.instance.addPostFrameCallback((_) {
                                  if (!mounted || !_pendingReset || _decodedImage == null) {
                                    return;
                                  }
                                  setState(() {
                                    _resetView(size);
                                    _pendingReset = false;
                                  });
                                });
                              } else {
                                _viewportSize = size;
                              }
                              return _buildCropper(size);
                            },
                          ),
                        ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class XhsAdaptiveCropPage extends StatefulWidget {
  const XhsAdaptiveCropPage({super.key});

  @override
  State<XhsAdaptiveCropPage> createState() => _XhsAdaptiveCropPageState();
}

class _XhsAdaptiveCropPageState extends State<XhsAdaptiveCropPage> {
  final ImagePicker _picker = ImagePicker();
  Uint8List? _sourceBytes;
  List<Uint8List> _slices = [];
  bool _processing = false;
  String? _error;
  bool _saving = false;
  img.Image? _decodedImage;

  Future<void> _pickImage() async {
    final picked = await _picker.pickImage(source: ImageSource.gallery);
    if (picked == null) {
      return;
    }
    final bytes = await picked.readAsBytes();
    setState(() {
      _sourceBytes = bytes;
      _slices = [];
      _error = null;
      _saving = false;
      _decodedImage = img.decodeImage(bytes);
    });
    await _process();
  }

  Future<void> _process() async {
    if (_sourceBytes == null) {
      return;
    }
    if (_decodedImage == null) {
      setState(() {
        _error = '无法解析图片';
        _slices = [];
      });
      return;
    }
    setState(() {
      _processing = true;
      _error = null;
      _saving = false;
    });
    try {
      final slices = await compute(_xhsSplitIsolate, {'bytes': _sourceBytes!});
      setState(() {
        _slices = slices;
      });
    } catch (e) {
      setState(() {
        _slices = [];
        _error = '切分失败: $e';
      });
    } finally {
      if (mounted) {
        setState(() {
          _processing = false;
        });
      }
    }
  }
  Future<void> _saveAllSlices() async {
    if (_slices.isEmpty || _saving) {
      return;
    }
    setState(() {
      _saving = true;
    });
    try {
      final int total = _slices.length;
      final int timestamp = DateTime.now().millisecondsSinceEpoch;
      int success = 0;
      for (int i = 0; i < total; i++) {
        final saved = await _saveBytesToGallery(
          _slices[i],
          'xhs_adaptive_${timestamp}_$i.png'
        );
        if (saved) {
          success++;
        }
      }
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('保存完成，成功 $success/$total 张')),
      );
    } catch (e) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('保存失败: $e')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('小红书自适应宽图切多张连续3:4竖图'),
        actions: [
          if (_slices.isNotEmpty)
            IconButton(
              onPressed: _saving ? null : _saveAllSlices,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.save_alt),
              tooltip: '保存到相册',
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _processing ? null : _pickImage,
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('选择图片'),
                  ),
                ),
              ],
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                _error!,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          if (_slices.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '已生成 ${_slices.length} 张 3:4 连续竖图',
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: _processing
                  ? const Center(child: CircularProgressIndicator())
                  : _slices.isEmpty
                      ? Center(
                          child: Text(
                            '请选择宽图后查看连续切图效果',
                            style: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.6)),
                          ),
                        )
                      : ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemBuilder: (context, index) {
                            return AspectRatio(
                              aspectRatio: 3 / 4,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: ExtendedImage.memory(
                                  _slices[index],
                                  fit: BoxFit.cover,
                                ),
                              ),
                            );
                          },
                          separatorBuilder: (_, __) => const SizedBox(width: 12),
                          itemCount: _slices.length,
                        ),
            ),
          ),
        ],
      ),
    );
  }
}

List<Uint8List> _extractGifFrames(Uint8List bytes) {
  final animation = img.decodeAnimation(bytes);
  if (animation == null || animation.length == 0) {
    throw StateError('未解析到GIF帧');
  }
  final List<Uint8List> frames = [];
  for (final frame in animation) {
    frames.add(Uint8List.fromList(img.encodePng(frame))); 
  }
  return frames;
}

Uint8List _roundCornersIsolate(Map<String, dynamic> params) {
  final Uint8List bytes = params['bytes'] as Uint8List;
  final double ratio = (params['ratio'] as double).clamp(0.0, 0.5);
  final img.Image? decoded = img.decodeImage(bytes);
  if (decoded == null) {
    throw StateError('无法解析图片');
  }
  final img.Image result = img.Image.from(decoded);
  final double radius = min(decoded.width, decoded.height) * ratio;
  if (radius <= 0) {
    return Uint8List.fromList(img.encodePng(result));
  }
  final double r = radius;
  for (int y = 0; y < result.height; y++) {
    for (int x = 0; x < result.width; x++) {
      bool keep = true;
      if (x < r && y < r) {
        keep = pow(x - r, 2) + pow(y - r, 2) <= r * r;
      } else if (x >= result.width - r && y < r) {
        keep = pow(x - (result.width - r - 1), 2) + pow(y - r, 2) <= r * r;
      } else if (x < r && y >= result.height - r) {
        keep = pow(x - r, 2) + pow(y - (result.height - r - 1), 2) <= r * r;
      } else if (x >= result.width - r && y >= result.height - r) {
        keep = pow(x - (result.width - r - 1), 2) + pow(y - (result.height - r - 1), 2) <= r * r;
      }
      if (!keep) {
        final int pixel = result.getPixel(x, y);
        final int newPixel = img.getColor(img.getRed(pixel), img.getGreen(pixel), img.getBlue(pixel), 0);
        result.setPixel(x, y, newPixel);
      }
    }
  }
  return Uint8List.fromList(img.encodePng(result));
}

Uint8List _xhsCropIsolate(Map<String, dynamic> params) {
  final Uint8List bytes = params['bytes'] as Uint8List;
  final img.Image? decoded = img.decodeImage(bytes);
  if (decoded == null) {
    throw StateError('无法解析图片');
  }
  final double targetRatio = 3 / 4;
  final double currentRatio = decoded.width / decoded.height;
  int cropWidth = decoded.width;
  int cropHeight = decoded.height;
  int offsetX = 0;
  int offsetY = 0;
  if (currentRatio > targetRatio) {
    cropHeight = decoded.height;
    cropWidth = (cropHeight * targetRatio).round();
    offsetX = ((decoded.width - cropWidth) / 2).round();
  } else {
    cropWidth = decoded.width;
    cropHeight = (cropWidth / targetRatio).round();
    if (cropHeight > decoded.height) {
      cropHeight = decoded.height;
    }
    offsetY = max(0, ((decoded.height - cropHeight) / 2).round());
  }
  final img.Image cropped = img.copyCrop(decoded, offsetX, offsetY, cropWidth, cropHeight);
  return Uint8List.fromList(img.encodePng(cropped));
}

List<Uint8List> _xhsSplitIsolate(Map<String, dynamic> params) {
  final Uint8List bytes = params['bytes'] as Uint8List;
  final img.Image? decoded = img.decodeImage(bytes);
  if (decoded == null) {
    throw StateError('无法解析图片');
  }
  final double targetRatio = 3 / 4;
  final double fSliceWidth = decoded.height * targetRatio;
  final int sliceWidth = max(1, fSliceWidth.round());
  if (sliceWidth >= decoded.width) {
    final double scale = decoded.width / sliceWidth;
    final int adjustedWidth = max(1, (sliceWidth * scale).round());
    final img.Image single = img.copyResize(decoded, width: adjustedWidth, height: decoded.height);
    final img.Image cropped = img.copyCrop(
      single,
      max(0, (single.width - sliceWidth) ~/ 2),
      0,
      min(sliceWidth, single.width),
      single.height,
    );
    return [Uint8List.fromList(img.encodePng(cropped))];
  }

  int x = 0;
  final List<Uint8List> slices = [];
  while (x < decoded.width) {
    int width = sliceWidth;
    if (x + width > decoded.width) {
      final int overflow = x + width - decoded.width;
      x = max(0, x - overflow ~/ 2);
      width = min(sliceWidth, decoded.width - x);
    }
    if (x + width > decoded.width) {
      width = decoded.width - x;
    }
    final img.Image slice = img.copyCrop(decoded, x, 0, width, decoded.height);
    slices.add(Uint8List.fromList(img.encodePng(slice)));
    x += width;
  }
  return slices;
}

Future<bool> _saveBytesToGallery(Uint8List bytes, String fileName) async {
  try {
    final result = await SaverGallery.saveImage(
      bytes,
      fileName: fileName,
      skipIfExists: false,
    );
    print(result.errorMessage);
    return result.isSuccess ?? false;
  } catch (e) {
    return false;
  }
}
