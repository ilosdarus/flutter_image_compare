import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image/image.dart' as img;
import 'package:saver_gallery/saver_gallery.dart';

/// 小红书宽图裁切功能页面
class XhsWideCropPage extends StatefulWidget {
  const XhsWideCropPage({super.key});

  @override
  State<XhsWideCropPage> createState() => _XhsWideCropPageState();
}

class _XhsWideCropPageState extends State<XhsWideCropPage> {
  final ImagePicker _picker = ImagePicker();
  
  Uint8List? _imageBytes;
  img.Image? _decodedImage;
  bool _loading = false;
  bool _saving = false;
  
  int _sectionCount = 1; // 分区数量
  double _cropOffset = 0.5; // 裁切偏移 (0-1)
  Color _fillColor = Colors.white; // 填充颜色
  Color _lastCustomColor = Colors.white; // 上次自定义颜色
  
  double? _singleSectionWidth; // 单个分区宽度
  double? _totalSectionsWidth; // 总分区宽度
  bool _needsCrop = false; // 是否需要裁切
  bool _needsFill = false; // 是否需要填充

  @override
  void initState() {
    super.initState();
  }

  Future<void> _pickImage() async {
    final picked = await _picker.pickImage(source: ImageSource.gallery);
    if (picked == null) return;

    setState(() => _loading = true);

    try {
      final bytes = await picked.readAsBytes();
      final decoded = img.decodeImage(bytes);
      
      if (decoded == null) {
        throw Exception('无法解析图片');
      }

      // 计算单张图宽度：宽度 = 图片高度 * 3 / 4
      final singleWidth = decoded.height * 3 / 4;
      
      // 根据图片宽度自动计算初始分区数
      final initialSections = (decoded.width / singleWidth).round().clamp(1, 10);
      
      setState(() {
        _imageBytes = bytes;
        _decodedImage = decoded;
        _singleSectionWidth = singleWidth;
        _sectionCount = initialSections;
        _updateCropStatus();
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('加载图片失败: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  void _updateCropStatus() {
    if (_decodedImage == null || _singleSectionWidth == null) return;
    
    _totalSectionsWidth = _singleSectionWidth! * _sectionCount;
    _needsCrop = _totalSectionsWidth! < _decodedImage!.width;
    _needsFill = _totalSectionsWidth! > _decodedImage!.width;
  }

  void _adjustSectionCount(int delta) {
    setState(() {
      _sectionCount = (_sectionCount + delta).clamp(1, 10);
      _updateCropStatus();
    });
  }

  void _showColorPicker() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('选择填充颜色'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 预设颜色
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _buildColorOption(Colors.black, '黑色'),
                _buildColorOption(Colors.white, '白色'),
                _buildColorOption(_lastCustomColor, '自定义'),
              ],
            ),
            const SizedBox(height: 16),
            // 自定义颜色按钮
            ElevatedButton.icon(
              onPressed: () {
                Navigator.pop(context);
                _showCustomColorPicker();
              },
              icon: const Icon(Icons.palette),
              label: const Text('打开调色板'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  Widget _buildColorOption(Color color, String label) {
    return GestureDetector(
      onTap: () {
        setState(() => _fillColor = color);
        Navigator.pop(context);
      },
      child: Column(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: color,
              border: Border.all(color: Colors.grey, width: 2),
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          const SizedBox(height: 4),
          Text(label, style: const TextStyle(fontSize: 12)),
        ],
      ),
    );
  }

  void _showCustomColorPicker() {
    Color tempColor = _lastCustomColor;
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('自定义颜色'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // RGB滑块
              _buildColorSlider('红色', tempColor.red, (value) {
                tempColor = Color.fromARGB(
                  tempColor.alpha,
                  value.round(),
                  tempColor.green,
                  tempColor.blue,
                );
              }),
              _buildColorSlider('绿色', tempColor.green, (value) {
                tempColor = Color.fromARGB(
                  tempColor.alpha,
                  tempColor.red,
                  value.round(),
                  tempColor.blue,
                );
              }),
              _buildColorSlider('蓝色', tempColor.blue, (value) {
                tempColor = Color.fromARGB(
                  tempColor.alpha,
                  tempColor.red,
                  tempColor.green,
                  value.round(),
                );
              }),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                height: 60,
                decoration: BoxDecoration(
                  color: tempColor,
                  border: Border.all(color: Colors.grey),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          ElevatedButton(
            onPressed: () {
              setState(() {
                _fillColor = tempColor;
                _lastCustomColor = tempColor;
              });
              Navigator.pop(context);
            },
            child: const Text('确定'),
          ),
        ],
      ),
    );
  }

  Widget _buildColorSlider(String label, int value, ValueChanged<double> onChanged) {
    return StatefulBuilder(
      builder: (context, setState) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$label: $value'),
          Slider(
            value: value.toDouble(),
            min: 0,
            max: 255,
            divisions: 255,
            onChanged: (v) {
              setState(() {});
              onChanged(v);
            },
          ),
        ],
      ),
    );
  }

  Future<void> _exportSections() async {
    if (_decodedImage == null || _singleSectionWidth == null) return;
    
    setState(() => _saving = true);
    
    try {
      final sections = await _generateSections();
      
      // 保存所有分区
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      int success = 0;
      
      for (int i = 0; i < sections.length; i++) {
        final saved = await _saveBytesToGallery(
          sections[i],
          'xhs_crop_${timestamp}_$i.png',
        );
        if (saved) success++;
      }
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('导出完成：$success/${sections.length} 张')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('导出失败: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<List<Uint8List>> _generateSections() async {
    if (_decodedImage == null || _singleSectionWidth == null) {
      return [];
    }
    
    final sections = <Uint8List>[];
    final sectionWidth = _singleSectionWidth!.round();
    final sectionHeight = _decodedImage!.height;
    
    if (_needsCrop) {
      // 需要裁切
      final totalWidth = sectionWidth * _sectionCount;
      final excessWidth = _decodedImage!.width - totalWidth;
      final startX = (excessWidth * _cropOffset).round();
      
      for (int i = 0; i < _sectionCount; i++) {
        final x = startX + (i * sectionWidth);
        final section = img.copyCrop(
          _decodedImage!,
          x,
          0,
          sectionWidth,
          sectionHeight,
        );
        sections.add(Uint8List.fromList(img.encodePng(section)));
      }
    } else if (_needsFill) {
      // 需要填充
      final totalWidth = sectionWidth * _sectionCount;
      final fillWidth = totalWidth - _decodedImage!.width;
      
      // 创建带填充的完整图像
      final filled = img.Image(totalWidth, sectionHeight);
      img.fill(filled, _fillColor.value);
      
      // 将原图复制到中间
      final offsetX = (fillWidth / 2).round();
      img.copyInto(filled, _decodedImage!, dstX: offsetX);
      
      // 分割
      for (int i = 0; i < _sectionCount; i++) {
        final x = i * sectionWidth;
        final section = img.copyCrop(
          filled,
          x,
          0,
          sectionWidth,
          sectionHeight,
        );
        sections.add(Uint8List.fromList(img.encodePng(section)));
      }
    } else {
      // 刚好分满
      for (int i = 0; i < _sectionCount; i++) {
        final x = i * sectionWidth;
        final section = img.copyCrop(
          _decodedImage!,
          x,
          0,
          sectionWidth,
          sectionHeight,
        );
        sections.add(Uint8List.fromList(img.encodePng(section)));
      }
    }
    
    return sections;
  }

  Future<bool> _saveBytesToGallery(Uint8List bytes, String fileName) async {
    try {
      final result = await SaverGallery.saveImage(
        bytes,
        fileName: fileName,
        skipIfExists: false,
      );
      return result.isSuccess == true;
    } catch (e) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    return Scaffold(
      appBar: AppBar(
        title: const Text('小红书宽图裁切'),
        actions: [
          if (_decodedImage != null)
            IconButton(
              icon: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.download),
              tooltip: '导出分区',
              onPressed: _saving ? null : _exportSections,
            ),
        ],
      ),
      body: Column(
        children: [
          // 选择图片按钮
          Padding(
            padding: const EdgeInsets.all(16),
            child: ElevatedButton.icon(
              onPressed: _loading ? null : _pickImage,
              icon: const Icon(Icons.add_photo_alternate),
              label: Text(_loading ? '加载中...' : '选择图片'),
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(double.infinity, 48),
              ),
            ),
          ),
          
          // 控制面板
          if (_decodedImage != null) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 图片信息
                      Text(
                        '图片尺寸: ${_decodedImage!.width} × ${_decodedImage!.height}',
                        style: theme.textTheme.bodyMedium,
                      ),
                      Text(
                        '单区宽度: ${_singleSectionWidth!.round()} px (3:4比例)',
                        style: theme.textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 16),
                      
                      // 分区数量调整
                      Row(
                        children: [
                          const Text('分区数量:', style: TextStyle(fontWeight: FontWeight.bold)),
                          const SizedBox(width: 8),
                          IconButton(
                            icon: const Icon(Icons.remove_circle_outline),
                            onPressed: _sectionCount > 1 ? () => _adjustSectionCount(-1) : null,
                          ),
                          Text(
                            '$_sectionCount',
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                          IconButton(
                            icon: const Icon(Icons.add_circle_outline),
                            onPressed: _sectionCount < 10 ? () => _adjustSectionCount(1) : null,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      
                      // 状态提示
                      if (_needsCrop)
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.content_cut, size: 16, color: theme.colorScheme.primary),
                                const SizedBox(width: 4),
                                Text(
                                  '需要裁切 (总宽 ${_totalSectionsWidth!.round()} < 图片宽 ${_decodedImage!.width})',
                                  style: TextStyle(color: theme.colorScheme.primary),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            const Text('裁切偏移:', style: TextStyle(fontSize: 12)),
                            Row(
                              children: [
                                const Text('左', style: TextStyle(fontSize: 12)),
                                Expanded(
                                  child: Slider(
                                    value: _cropOffset,
                                    onChanged: (value) {
                                      setState(() => _cropOffset = value);
                                    },
                                  ),
                                ),
                                const Text('右', style: TextStyle(fontSize: 12)),
                              ],
                            ),
                          ],
                        )
                      else if (_needsFill)
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.format_paint, size: 16, color: theme.colorScheme.secondary),
                                const SizedBox(width: 4),
                                Text(
                                  '需要填充 (总宽 ${_totalSectionsWidth!.round()} > 图片宽 ${_decodedImage!.width})',
                                  style: TextStyle(color: theme.colorScheme.secondary),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                const Text('填充颜色:', style: TextStyle(fontSize: 12)),
                                const SizedBox(width: 8),
                                GestureDetector(
                                  onTap: _showColorPicker,
                                  child: Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: _fillColor,
                                      border: Border.all(color: Colors.grey),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                TextButton.icon(
                                  onPressed: _showColorPicker,
                                  icon: const Icon(Icons.palette, size: 16),
                                  label: const Text('选择颜色'),
                                ),
                              ],
                            ),
                          ],
                        )
                      else
                        Row(
                          children: [
                            Icon(Icons.check_circle, size: 16, color: theme.colorScheme.tertiary),
                            const SizedBox(width: 4),
                            Text(
                              '刚好分满 (总宽 ${_totalSectionsWidth!.round()} = 图片宽 ${_decodedImage!.width})',
                              style: TextStyle(color: theme.colorScheme.tertiary),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
            
            // 预览区域
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: _buildPreview(),
              ),
            ),
          ] else
            Expanded(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.photo_size_select_large,
                      size: 64,
                      color: theme.textTheme.bodyLarge?.color?.withOpacity(0.3),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      '请选择一张宽图开始裁切',
                      style: TextStyle(
                        color: theme.textTheme.bodyLarge?.color?.withOpacity(0.6),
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

  Widget _buildPreview() {
    if (_imageBytes == null) return const SizedBox.shrink();
    
    return FutureBuilder<List<Uint8List>>(
      future: _generateSections(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        
        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return const Center(child: Text('无法生成预览'));
        }
        
        final sections = snapshot.data!;
        
        return ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: sections.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (context, index) {
            return Column(
              children: [
                Expanded(
                  child: AspectRatio(
                    aspectRatio: 3 / 4,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.memory(
                        sections[index],
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '分区 ${index + 1}',
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
