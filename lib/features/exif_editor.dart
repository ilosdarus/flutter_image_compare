import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:exif/exif.dart';

/// EXIF查看功能页面
class ExifEditorPage extends StatefulWidget {
  const ExifEditorPage({super.key});

  @override
  State<ExifEditorPage> createState() => _ExifEditorPageState();
}

class _ExifEditorPageState extends State<ExifEditorPage> with SingleTickerProviderStateMixin {
  final ImagePicker _picker = ImagePicker();
  File? _selectedImage;
  Map<String, IfdTag>? _exifData;
  bool _loading = false;
  String? _error;
  late TabController _tabController;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  bool _enableTranslation = true; // 翻译开关，默认启用

  // 简略模式显示的常用字段（精简版）
  static const Set<String> _commonFields = {
    // 基本信息
    'Make', 'Model', 'Software', 'DateTime',
    // 曝光参数
    'ExposureTime', 'FNumber', 'ISOSpeedRatings', 'ExposureBiasValue',
    // 焦距和镜头
    'FocalLength', 'FocalLengthIn35mmFilm', 'LensModel',
    // 其他常用
    'Flash', 'WhiteBalance', 'ColorSpace', 'MeteringMode',
    // 图像属性
    'ImageWidth', 'ImageLength', 'Orientation',
    // GPS（如果有）
    'GPSLatitude', 'GPSLongitude', 'GPSAltitude',
  };

  // EXIF值的中文翻译
  static const Map<String, Map<String, String>> _valueTranslation = {
    'Orientation': {
      'Horizontal (normal)': '水平（正常）',
      'Mirrored horizontal': '水平镜像',
      'Rotated 180': '旋转180°',
      'Mirrored vertical': '垂直镜像',
      'Mirrored horizontal then rotated 90 CCW': '水平镜像后逆时针旋转90°',
      'Rotated 90 CW': '顺时针旋转90°',
      'Mirrored horizontal then rotated 90 CW': '水平镜像后顺时针旋转90°',
      'Rotated 90 CCW': '逆时针旋转90°',
    },
    'ResolutionUnit': {
      'Not Absolute': '非绝对',
      'Pixels/Inch': '像素/英寸',
      'Pixels/Centimeter': '像素/厘米',
    },
    'YCbCrPositioning': {
      'Centered': '居中',
      'Co-sited': '共址',
    },
    'ExposureProgram': {
      'Unidentified': '未识别',
      'Manual': '手动',
      'Program Normal': '程序自动',
      'Aperture Priority': '光圈优先',
      'Shutter Priority': '快门优先',
      'Program Creative': '创意程序',
      'Program Action': '动作程序',
      'Portrait Mode': '人像模式',
      'Landscape Mode': '风景模式',
    },
    'MeteringMode': {
      'Unidentified': '未识别',
      'Average': '平均',
      'CenterWeightedAverage': '中央重点平均',
      'Spot': '点测光',
      'MultiSpot': '多点',
      'Pattern': '评价测光',
      'Partial': '局部',
      'other': '其他',
    },
    'LightSource': {
      'Unknown': '未知',
      'Daylight': '日光',
      'Fluorescent': '荧光灯',
      'Tungsten (incandescent light)': '钨丝灯（白炽灯）',
      'Flash': '闪光灯',
      'Fine weather': '晴天',
      'Cloudy weather': '阴天',
      'Shade': '阴影',
      'Daylight fluorescent (D 5700 - 7100K)': '日光荧光灯 (D 5700-7100K)',
      'Day white fluorescent (N 4600 - 5400K)': '日白荧光灯 (N 4600-5400K)',
      'Cool white fluorescent (W 3900 - 4500K)': '冷白荧光灯 (W 3900-4500K)',
      'White fluorescent (WW 3200 - 3700K)': '白色荧光灯 (WW 3200-3700K)',
      'Standard light A': '标准光源A',
      'Standard light B': '标准光源B',
      'Standard light C': '标准光源C',
      'D55': 'D55',
      'D65': 'D65',
      'D75': 'D75',
      'D50': 'D50',
      'ISO studio tungsten': 'ISO演播室钨丝灯',
      'other light source': '其他光源',
    },
    'Flash': {
      'Flash did not fire': '闪光灯未闪光',
      'Flash fired': '闪光灯闪光',
      'Strobe return light not detected': '闪光灯回光未检测到',
      'Strobe return light detected': '闪光灯回光已检测到',
      'Flash fired, compulsory flash mode': '闪光灯闪光，强制闪光模式',
      'Flash fired, compulsory flash mode, return light not detected': '闪光灯闪光，强制模式，回光未检测到',
      'Flash fired, compulsory flash mode, return light detected': '闪光灯闪光，强制模式，回光已检测到',
      'Flash did not fire, compulsory flash mode': '闪光灯未闪光，强制闪光模式',
      'Flash did not fire, auto mode': '闪光灯未闪光，自动模式',
      'Flash fired, auto mode': '闪光灯闪光，自动模式',
      'Flash fired, auto mode, return light not detected': '闪光灯闪光，自动模式，回光未检测到',
      'Flash fired, auto mode, return light detected': '闪光灯闪光，自动模式，回光已检测到',
      'No flash function': '无闪光功能',
      'Flash fired, red-eye reduction mode': '闪光灯闪光，红眼消除模式',
      'Flash fired, red-eye reduction mode, return light not detected': '闪光灯闪光，红眼消除，回光未检测到',
      'Flash fired, red-eye reduction mode, return light detected': '闪光灯闪光，红眼消除，回光已检测到',
      'Flash fired, compulsory flash mode, red-eye reduction mode': '闪光灯闪光，强制模式，红眼消除',
      'Flash fired, auto mode, red-eye reduction mode': '闪光灯闪光，自动模式，红眼消除',
    },
    'ColorSpace': {
      'sRGB': 'sRGB',
      'Adobe RGB': 'Adobe RGB',
      'Uncalibrated': '未校准',
    },
    'WhiteBalance': {
      'Auto': '自动',
      'Manual': '手动',
    },
    'ExposureMode': {
      'Auto Exposure': '自动曝光',
      'Manual Exposure': '手动曝光',
      'Auto Bracket': '自动包围曝光',
    },
    'SceneCaptureType': {
      'Standard': '标准',
      'Landscape': '风景',
      'Portrait': '人像',
      'Night]': '夜景',
    },
    'GainControl': {
      'None': '无',
      'Low gain up': '低增益增强',
      'High gain up': '高增益增强',
      'Low gain down': '低增益减弱',
      'High gain down': '高增益减弱',
    },
    'Contrast': {
      'Normal': '正常',
      'Soft': '柔和',
      'Hard': '强烈',
    },
    'Saturation': {
      'Normal': '正常',
      'Soft': '低饱和度',
      'Hard': '高饱和度',
    },
    'Sharpness': {
      'Normal': '正常',
      'Soft': '柔和',
      'Hard': '锐利',
    },
    'SensingMethod': {
      'Not defined': '未定义',
      'One-chip color area': '单芯片彩色区域',
      'Two-chip color area': '双芯片彩色区域',
      'Three-chip color area': '三芯片彩色区域',
      'Color sequential area': '彩色顺序区域',
      'Trilinear': '三线性',
      'Color sequential linear': '彩色顺序线性',
    },
    'FileSource': {
      'Film Scanner': '胶片扫描仪',
      'Reflection Print Scanner': '反射打印扫描仪',
      'Digital Camera': '数码相机',
    },
    'SceneType': {
      'Directly Photographed': '直接拍摄',
    },
    'CustomRendered': {
      'Normal': '正常处理',
      'Custom': '自定义处理',
    },
    'Compression': {
      'Uncompressed': '未压缩',
      'JPEG': 'JPEG',
      'LZW': 'LZW',
      'PackBits': 'PackBits',
    },
  };

  // EXIF字段的中文翻译（完整版）
  static const Map<String, String> _fieldTranslation = {
    // 基本信息
    'Make': '制造商',
    'Model': '型号',
    'Software': '软件',
    'Artist': '作者',
    'Copyright': '版权',
    'ImageDescription': '图像描述',
    'HostComputer': '主机',
    
    // 时间信息
    'DateTime': '拍摄时间',
    'DateTimeOriginal': '原始时间',
    'DateTimeDigitized': '数字化时间',
    'SubSecTime': '亚秒时间',
    'SubSecTimeOriginal': '原始亚秒时间',
    'SubSecTimeDigitized': '数字化亚秒时间',
    'OffsetTime': '时区偏移',
    'OffsetTimeOriginal': '原始时区偏移',
    'OffsetTimeDigitized': '数字化时区偏移',
    
    // 曝光参数
    'ExposureTime': '曝光时间',
    'FNumber': '光圈值',
    'ExposureProgram': '曝光程序',
    'ISOSpeedRatings': '感光度',
    'ISOSpeed': '感光度',
    'SensitivityType': '感光度类型',
    'RecommendedExposureIndex': '推荐曝光指数',
    'ShutterSpeedValue': '快门速度值',
    'ApertureValue': '光圈值',
    'BrightnessValue': '亮度值',
    'ExposureBiasValue': '曝光补偿',
    'MaxApertureValue': '最大光圈值',
    'ExposureMode': '曝光模式',
    'ExposureIndex': '曝光指数',
    
    // 焦距和镜头
    'FocalLength': '焦距',
    'FocalLengthIn35mmFilm': '35mm等效焦距',
    'LensModel': '镜头型号',
    'LensMake': '镜头制造商',
    'LensSpecification': '镜头规格',
    'LensSerialNumber': '镜头序列号',
    'FocalPlaneXResolution': '焦平面X分辨率',
    'FocalPlaneYResolution': '焦平面Y分辨率',
    'FocalPlaneResolutionUnit': '焦平面分辨率单位',
    
    // 闪光灯
    'Flash': '闪光灯',
    'FlashEnergy': '闪光灯能量',
    'FlashPixVersion': 'FlashPix版本',
    
    // 白平衡和色彩
    'WhiteBalance': '白平衡',
    'WhitePoint': '白点',
    'ColorSpace': '色彩空间',
    'Contrast': '对比度',
    'Saturation': '饱和度',
    'Sharpness': '锐度',
    'LightSource': '光源',
    'SceneType': '场景类型',
    'SceneCaptureType': '场景捕获类型',
    'GainControl': '增益控制',
    'DigitalZoomRatio': '数字变焦比',
    'PrimaryChromaticities': '原色度',
    'YCbCrCoefficients': 'YCbCr系数',
    
    // GPS信息
    'GPSInfo': 'GPS信息',
    'GPSVersionID': 'GPS版本',
    'GPSLatitude': 'GPS纬度',
    'GPSLongitude': 'GPS经度',
    'GPSAltitude': 'GPS海拔',
    'GPSLatitudeRef': 'GPS纬度参考',
    'GPSLongitudeRef': 'GPS经度参考',
    'GPSAltitudeRef': 'GPS海拔参考',
    'GPSTimeStamp': 'GPS时间戳',
    'GPSDate': 'GPS日期',
    'GPSSpeed': 'GPS速度',
    'GPSSpeedRef': 'GPS速度参考',
    'GPSImgDirection': 'GPS图像方向',
    'GPSImgDirectionRef': 'GPS图像方向参考',
    'GPSDestBearing': 'GPS目标方位',
    'GPSDestBearingRef': 'GPS目标方位参考',
    
    // 图像属性
    'ImageWidth': '图像宽度',
    'ImageLength': '图像高度',
    'ExifImageWidth': 'EXIF图像宽度',
    'ExifImageLength': 'EXIF图像高度',
    'Orientation': '方向',
    'XResolution': '水平分辨率',
    'YResolution': '垂直分辨率',
    'ResolutionUnit': '分辨率单位',
    'BitsPerSample': '每样本位数',
    'Compression': '压缩方式',
    'PhotometricInterpretation': '光度解释',
    'SamplesPerPixel': '每像素样本数',
    'PlanarConfiguration': '平面配置',
    'YCbCrPositioning': 'YCbCr定位',
    'YCbCrSubSampling': 'YCbCr子采样',
    
    // 其他
    'ExifVersion': 'EXIF版本',
    'ComponentsConfiguration': '组件配置',
    'CompressedBitsPerPixel': '压缩位/像素',
    'MeteringMode': '测光模式',
    'SubjectDistance': '主体距离',
    'SubjectDistanceRange': '主体距离范围',
    'FileSource': '文件源',
    'SensingMethod': '传感方法',
    'CustomRendered': '自定义渲染',
    'ImageUniqueID': '图像唯一ID',
    'CameraOwnerName': '相机所有者',
    'BodySerialNumber': '机身序列号',
    'UserComment': '用户注释',
  };

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final picked = await _picker.pickImage(source: ImageSource.gallery);
    if (picked == null) return;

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
        setState(() => _loading = false);
      }
    }
  }

  // 提取标签的实际名称（去除IFD前缀）
  String _extractTagName(String fullKey) {
    // exif库的标签格式: "IFD名称 标签名称"，如 "Image Make", "EXIF ExposureTime"
    final parts = fullKey.split(' ');
    if (parts.length > 1) {
      return parts.sublist(1).join(' '); // 返回去除第一个部分后的内容
    }
    return fullKey;
  }

  List<MapEntry<String, IfdTag>> _getFilteredEntries(bool isSimpleMode) {
    if (_exifData == null) return [];
    
    var entries = _exifData!.entries.toList();
    
    // 简略模式：只显示常用字段
    if (isSimpleMode) {
      entries = entries.where((e) {
        final tagName = _extractTagName(e.key);
        return _commonFields.contains(tagName);
      }).toList();
      
      // 去重：如果标签名重复（去除IFD前缀后），只保留第一个
      final seenTagNames = <String>{};
      entries = entries.where((e) {
        final tagName = _extractTagName(e.key);
        if (seenTagNames.contains(tagName)) {
          return false; // 重复，丢弃
        }
        seenTagNames.add(tagName);
        return true; // 首次出现，保留
      }).toList();
    }
    
    // 搜索过滤
    if (_searchQuery.isNotEmpty) {
      entries = entries.where((e) {
        final key = e.key.toLowerCase();
        final tagName = _extractTagName(e.key);
        final value = e.value.printable.toLowerCase();
        final translated = _fieldTranslation[tagName]?.toLowerCase() ?? '';
        final query = _searchQuery.toLowerCase();
        return key.contains(query) || value.contains(query) || translated.contains(query);
      }).toList();
    }
    
    return entries;
  }


  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    return Scaffold(
      appBar: AppBar(
        title: const Text('EXIF查看'),
        actions: [
          if (_exifData != null)
            IconButton(
              icon: Icon(_enableTranslation ? Icons.translate : Icons.translate_outlined),
              tooltip: _enableTranslation ? '关闭翻译' : '开启翻译',
              onPressed: () {
                setState(() {
                  _enableTranslation = !_enableTranslation;
                });
              },
            ),
        ],
        bottom: _exifData != null
            ? TabBar(
                controller: _tabController,
                tabs: const [
                  Tab(text: '简略模式'),
                  Tab(text: '详细模式'),
                ],
              )
            : null,
      ),
      body: Column(
        children: [
          // 选择图片按钮
          Padding(
            padding: const EdgeInsets.all(16),
            child: ElevatedButton.icon(
              onPressed: _loading ? null : _pickImage,
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: Text(_loading ? '读取中...' : '选择图片'),
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(double.infinity, 48),
              ),
            ),
          ),
          
          // 错误提示
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                _error!,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          
          // 图片预览
          if (_selectedImage != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.file(
                  _selectedImage!,
                  height: 200,
                  width: double.infinity,
                  fit: BoxFit.cover,
                ),
              ),
            ),
          
          // 搜索框
          if (_exifData != null && _exifData!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: '搜索EXIF字段...',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                        )
                      : null,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onChanged: (value) {
                  setState(() => _searchQuery = value);
                },
              ),
            ),
          
          // 内容区域
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _exifData == null || _exifData!.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _selectedImage == null
                                  ? Icons.photo_outlined
                                  : Icons.info_outline,
                              size: 48,
                              color: theme.textTheme.bodyLarge?.color?.withOpacity(0.5),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              _selectedImage == null
                                  ? '请选择一张图片以查看 EXIF 信息'
                                  : '未检测到可用的 EXIF 数据\n（屏幕截图通常不包含 EXIF）',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: theme.textTheme.bodyLarge?.color?.withOpacity(0.7),
                              ),
                            ),
                          ],
                        ),
                      )
                    : TabBarView(
                        controller: _tabController,
                        children: [
                          _buildExifList(true),
                          _buildExifList(false),
                        ],
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildExifList(bool isSimpleMode) {
    final entries = _getFilteredEntries(isSimpleMode);
    
    if (entries.isEmpty) {
      return Center(
        child: Text(
          _searchQuery.isNotEmpty ? '未找到匹配的字段' : '暂无数据',
          style: TextStyle(
            color: Theme.of(context).textTheme.bodyLarge?.color?.withOpacity(0.7),
          ),
        ),
      );
    }
    
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: entries.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final entry = entries[index];
        final key = entry.key;
        final value = entry.value;
        final tagName = _extractTagName(key);
        
        // 根据翻译开关决定显示内容
        String displayKey;
        if (_enableTranslation) {
          // 启用翻译：简略模式显示翻译，详细模式显示"IFD名 翻译"
          final translated = _fieldTranslation[tagName];
          if (isSimpleMode) {
            displayKey = translated ?? tagName;
          } else {
            // 详细模式：保留IFD前缀，但翻译标签名
            final parts = key.split(' ');
            if (parts.length > 1 && translated != null) {
              displayKey = '${parts[0]} $translated';
            } else {
              displayKey = key;
            }
          }
        } else {
          // 禁用翻译：显示原始键名
          displayKey = isSimpleMode ? tagName : key;
        }
        
        // 翻译值
        String displayValue = value.printable;
        if (_enableTranslation && _valueTranslation.containsKey(tagName)) {
          final valueMap = _valueTranslation[tagName]!;
          displayValue = valueMap[value.printable] ?? value.printable;
        }
        
        return ListTile(
          title: Text(
            displayKey,
            style: const TextStyle(fontWeight: FontWeight.w500),
          ),
          subtitle: Text(displayValue),
        );
      },
    );
  }
}
