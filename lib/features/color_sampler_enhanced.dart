import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// 颜色取样器增强版
class ColorSamplerEnhancedPage extends StatefulWidget {
  const ColorSamplerEnhancedPage({super.key});

  @override
  State<ColorSamplerEnhancedPage> createState() => _ColorSamplerEnhancedPageState();
}

class _ColorSamplerEnhancedPageState extends State<ColorSamplerEnhancedPage> with TickerProviderStateMixin {
  final ImagePicker _picker = ImagePicker();
  final GlobalKey _historyButtonKey = GlobalKey();
  final GlobalKey _imageContainerKey = GlobalKey();
  
  Uint8List? _imageBytes;
  int? _imageWidth;
  int? _imageHeight;
  Uint8List? _pixelRgba;
  bool _loading = false;
  
  Color? _currentColor;
  Offset? _tapPixel;
  
  // 已保存的颜色历史（颜色 + 像素位置）
  final List<Map<String, dynamic>> _colorHistory = [];
  
  // 连续移动控制
  Timer? _continuousMoveTimer;
  int _moveDx = 0;
  int _moveDy = 0;
  
  // 动画控制
  AnimationController? _flyAnimationController;
  Animation<Offset>? _flyAnimation;
  Animation<double>? _scaleAnimation;
  OverlayEntry? _flyOverlay;
  Offset? _startPosition;
  
  // Bottom Sheet控制
  final DraggableScrollableController _sheetController = DraggableScrollableController();
  double _sheetSize = 0.08; // 当前sheet大小

  Future<void> _pickImage() async {
    final picked = await _picker.pickImage(source: ImageSource.gallery);
    if (picked == null) return;

    setState(() => _loading = true);

    final bytes = await picked.readAsBytes();
    try {
      final result = await compute(_decodeImageForSampler, bytes);
      if (!mounted) return;
      setState(() {
        _imageBytes = bytes;
        _imageWidth = result['width'] as int;
        _imageHeight = result['height'] as int;
        _pixelRgba = result['pixels'] as Uint8List;
        _loading = false;
      });
      
      // 自动取样图像中心点
      _sampleCenterPoint();
      
      // 延迟一下弹出sheet，等待图像渲染完成
      Future.delayed(const Duration(milliseconds: 300), () {
        if (mounted && _sheetController.isAttached) {
          _sheetController.animateTo(
            0.5,
            duration: const Duration(milliseconds: 400),
            curve: Curves.easeOut,
          );
        }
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
        _loading = false;
      });
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('解析图片失败，请更换图片后重试')),
      );
    }
  }

  Color? _getColorAtPixel(int x, int y) {
    if (_pixelRgba == null || _imageWidth == null || _imageHeight == null) {
      return null;
    }
    
    if (x < 0 || y < 0 || x >= _imageWidth! || y >= _imageHeight!) {
      return null;
    }
    
    final int baseIndex = ((y * _imageWidth!) + x) * 4;
    if (baseIndex + 3 >= _pixelRgba!.length) {
      return null;
    }
    
    final int r = _pixelRgba![baseIndex];
    final int g = _pixelRgba![baseIndex + 1];
    final int b = _pixelRgba![baseIndex + 2];
    final int a = _pixelRgba![baseIndex + 3];
    
    return Color.fromARGB(a, r, g, b);
  }

  void _handleTapOrDrag(Offset localPosition, Size containerSize) {
    if (_pixelRgba == null || _imageWidth == null || _imageHeight == null) return;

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

    final color = _getColorAtPixel(pixelX, pixelY);
    if (color != null) {
      setState(() {
        _currentColor = color;
        _tapPixel = Offset(pixelX.toDouble(), pixelY.toDouble());
      });
    }
  }

  void _adjustPixel(int dx, int dy) {
    if (_tapPixel == null) return;
    
    final newX = (_tapPixel!.dx + dx).clamp(0, (_imageWidth ?? 1) - 1).toInt();
    final newY = (_tapPixel!.dy + dy).clamp(0, (_imageHeight ?? 1) - 1).toInt();
    
    final color = _getColorAtPixel(newX, newY);
    if (color != null) {
      setState(() {
        _currentColor = color;
        _tapPixel = Offset(newX.toDouble(), newY.toDouble());
      });
    }
  }

  void _saveToHistory() {
    if (_currentColor == null || _tapPixel == null) return;
    
    // 检查是否已存在
    final exists = _colorHistory.any((item) => 
      item['color'] == _currentColor && 
      item['pixel'].dx == _tapPixel!.dx && 
      item['pixel'].dy == _tapPixel!.dy
    );
    
    if (!exists) {
      // 播放飞入动画
      _playFlyAnimation();
      
      setState(() {
        _colorHistory.add({
          'color': _currentColor!,
          'pixel': _tapPixel!,
        });
        if (_colorHistory.length > 20) {
          _colorHistory.removeAt(0);
        }
      });
    } else {
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('该颜色已存在于历史中'),
          duration: Duration(seconds: 1),
        ),
      );
    }
  }
  
  void _playFlyAnimation() {
    if (_currentColor == null || _tapPixel == null) return;
    
    // 获取图片容器的RenderBox
    final RenderBox? imageContainerBox = _imageContainerKey.currentContext?.findRenderObject() as RenderBox?;
    if (imageContainerBox == null) return;
    
    final containerSize = imageContainerBox.size;
    final containerPosition = imageContainerBox.localToGlobal(Offset.zero);
    
    // 计算图片在容器中的实际显示位置和尺寸
    if (_imageWidth == null || _imageHeight == null) return;
    
    final double imageWidth = _imageWidth!.toDouble();
    final double imageHeight = _imageHeight!.toDouble();
    final double scale = min(containerSize.width / imageWidth, containerSize.height / imageHeight);
    final double displayWidth = imageWidth * scale;
    final double displayHeight = imageHeight * scale;
    final double offsetX = (containerSize.width - displayWidth) / 2;
    final double offsetY = (containerSize.height - displayHeight) / 2;
    
    // 计算取样器在屏幕上的绝对位置
    final displayX = containerPosition.dx + offsetX + (_tapPixel!.dx * scale);
    final displayY = containerPosition.dy + offsetY + (_tapPixel!.dy * scale);
    _startPosition = Offset(displayX, displayY);
    
    // 获取历史按钮的位置
    final RenderBox? historyButtonBox = _historyButtonKey.currentContext?.findRenderObject() as RenderBox?;
    Offset endPosition;
    
    if (historyButtonBox != null) {
      final buttonPosition = historyButtonBox.localToGlobal(Offset.zero);
      endPosition = Offset(
        buttonPosition.dx + historyButtonBox.size.width / 2,
        buttonPosition.dy + historyButtonBox.size.height / 2,
      );
    } else {
      // 如果找不到按钮，默认飞到右上角
      final size = MediaQuery.of(context).size;
      endPosition = Offset(size.width - 50, 50);
    }
    
    // 创建动画控制器
    _flyAnimationController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );
    
    _flyAnimation = Tween<Offset>(
      begin: _startPosition!,
      end: endPosition,
    ).animate(CurvedAnimation(
      parent: _flyAnimationController!,
      curve: Curves.decelerate, // 一直减速
    ));
    
    // 缩小动画：在最后30%的时间里从100%缩小到0%
    _scaleAnimation = Tween<double>(
      begin: 1.0,
      end: 0.0,
    ).animate(CurvedAnimation(
      parent: _flyAnimationController!,
      curve: const Interval(0.7, 1.0, curve: Curves.decelerate),
    ));
    
    // 创建Overlay
    _flyOverlay = OverlayEntry(
      builder: (context) => AnimatedBuilder(
        animation: _flyAnimationController!,
        builder: (context, child) {
          final scale = _scaleAnimation!.value;
          return Positioned(
            left: _flyAnimation!.value.dx - 15,
            top: _flyAnimation!.value.dy - 15,
            child: IgnorePointer(
              child: Opacity(
                opacity: scale,
                child: Transform.scale(
                  scale: scale,
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: _currentColor,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: _currentColor!.withOpacity(0.5),
                          blurRadius: 10,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
    
    // 添加到Overlay
    Overlay.of(context).insert(_flyOverlay!);
    
    // 启动动画
    _flyAnimationController!.forward().then((_) {
      // 动画完成后移除Overlay
      _flyOverlay?.remove();
      _flyOverlay = null;
      _flyAnimationController?.dispose();
      _flyAnimationController = null;
    });
  }

  void _showColorHistory() {
    showModalBottomSheet(
      context: context,
      builder: (context) => Container(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text(
                  '颜色历史',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                if (_colorHistory.isNotEmpty)
                  TextButton.icon(
                    onPressed: () {
                      setState(() {
                        _colorHistory.clear();
                      });
                      Navigator.pop(context);
                    },
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: const Text('清空'),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            if (_colorHistory.isEmpty)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: Text('还没有保存任何颜色'),
                ),
              )
            else
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: _colorHistory.reversed.map((item) {
                  final color = item['color'] as Color;
                  final pixel = item['pixel'] as Offset;
                  return GestureDetector(
                    onTap: () {
                      setState(() {
                        _currentColor = color;
                        _tapPixel = pixel;
                      });
                      Navigator.pop(context);
                    },
                    child: Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: _currentColor == color && _tapPixel == pixel
                              ? Theme.of(context).colorScheme.primary
                              : Colors.grey,
                          width: _currentColor == color && _tapPixel == pixel ? 3 : 1,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                            decoration: const BoxDecoration(
                              color: Colors.black54,
                              borderRadius: BorderRadius.only(
                                bottomLeft: Radius.circular(6),
                                bottomRight: Radius.circular(6),
                              ),
                            ),
                            child: Text(
                              '(${pixel.dx.toInt()},${pixel.dy.toInt()})',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  void _startContinuousMove(int dx, int dy) {
    _moveDx = dx;
    _moveDy = dy;
    _continuousMoveTimer?.cancel();
    _continuousMoveTimer = Timer.periodic(const Duration(milliseconds: 100), (timer) {
      _adjustPixel(_moveDx, _moveDy);
    });
  }

  void _stopContinuousMove() {
    _continuousMoveTimer?.cancel();
    _continuousMoveTimer = null;
  }

  void _sampleCenterPoint() {
    if (_imageWidth == null || _imageHeight == null || _pixelRgba == null) return;
    
    final centerX = (_imageWidth! / 2).floor();
    final centerY = (_imageHeight! / 2).floor();
    final color = _getColorAtPixel(centerX, centerY);
    
    if (color != null) {
      setState(() {
        _currentColor = color;
        _tapPixel = Offset(centerX.toDouble(), centerY.toDouble());
      });
    }
  }

  @override
  void dispose() {
    _continuousMoveTimer?.cancel();
    _flyAnimationController?.dispose();
    _flyOverlay?.remove();
    _sheetController.dispose();
    // 清除当前显示的 SnackBar
    ScaffoldMessenger.maybeOf(context)?.clearSnackBars();
    super.dispose();
  }


  String _colorToHex(Color color) {
    final String r = color.red.toRadixString(16).padLeft(2, '0');
    final String g = color.green.toRadixString(16).padLeft(2, '0');
    final String b = color.blue.toRadixString(16).padLeft(2, '0');
    return '#${(r + g + b).toUpperCase()}';
  }

  String _colorToRgb(Color color) {
    return 'RGB(${color.red}, ${color.green}, ${color.blue})';
  }

  String _colorToHsl(Color color) {
    final r = color.red / 255;
    final g = color.green / 255;
    final b = color.blue / 255;
    
    final max = [r, g, b].reduce((a, b) => a > b ? a : b);
    final min = [r, g, b].reduce((a, b) => a < b ? a : b);
    final delta = max - min;
    
    double h = 0;
    double s = 0;
    final l = (max + min) / 2;
    
    if (delta != 0) {
      s = l > 0.5 ? delta / (2 - max - min) : delta / (max + min);
      
      if (max == r) {
        h = ((g - b) / delta + (g < b ? 6 : 0)) / 6;
      } else if (max == g) {
        h = ((b - r) / delta + 2) / 6;
      } else {
        h = ((r - g) / delta + 4) / 6;
      }
    }
    
    return 'HSL(${(h * 360).round()}°, ${(s * 100).round()}%, ${(l * 100).round()}%)';
  }

  String _colorToHsv(Color color) {
    final r = color.red / 255;
    final g = color.green / 255;
    final b = color.blue / 255;
    
    final max = [r, g, b].reduce((a, b) => a > b ? a : b);
    final min = [r, g, b].reduce((a, b) => a < b ? a : b);
    final delta = max - min;
    
    double h = 0;
    final s = max == 0 ? 0.0 : delta / max;
    final v = max;
    
    if (delta != 0) {
      if (max == r) {
        h = ((g - b) / delta + (g < b ? 6 : 0)) / 6;
      } else if (max == g) {
        h = ((b - r) / delta + 2) / 6;
      } else {
        h = ((r - g) / delta + 4) / 6;
      }
    }
    
    return 'HSV(${(h * 360).round()}°, ${(s * 100).round()}%, ${(v * 100).round()}%)';
  }

  void _copyToClipboard(String text, String label) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已复制 $label: $text')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    return Scaffold(
      appBar: AppBar(
        title: const Text('颜色取样器（增强版）'),
        actions: [
          IconButton(
            key: _historyButtonKey,
            icon: _colorHistory.isNotEmpty
                ? Badge(
                    label: Text('${_colorHistory.length}'),
                    child: const Icon(Icons.palette),
                  )
                : const Icon(Icons.palette),
            tooltip: '颜色历史',
            onPressed: _colorHistory.isNotEmpty ? _showColorHistory : null,
          ),
          IconButton(
            icon: const Icon(Icons.add_photo_alternate),
            tooltip: '选择图片',
            onPressed: _loading ? null : _pickImage,
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          // 计算上移量
          final availableHeight = constraints.maxHeight;
          final currentSheetHeight = availableHeight * _sheetSize;
          final minSheetHeight = availableHeight * 0.08;
          final expandedHeight = currentSheetHeight - minSheetHeight;
          final offsetY = expandedHeight > 0 ? -expandedHeight * 0.5 : 0.0;
          
          return Stack(
            children: [
              // 图片显示区域（带偏移）
              TweenAnimationBuilder<double>(
                tween: Tween(begin: offsetY, end: offsetY),
                duration: const Duration(milliseconds: 100),
                curve: Curves.linear,
                builder: (context, value, child) {
                  return Transform.translate(
                    offset: Offset(0, value),
                    child: child,
                  );
                },
                child: LayoutBuilder(
                  builder: (context, imageConstraints) {
                    final Size boxSize = Size(imageConstraints.maxWidth, imageConstraints.maxHeight);
                    
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: _imageBytes == null
                          ? (details) => _pickImage()
                          : (_loading || _pixelRgba == null
                              ? null
                              : (details) => _handleTapOrDrag(details.localPosition, boxSize)),
                      onPanUpdate: _loading || _pixelRgba == null
                          ? null
                          : (details) => _handleTapOrDrag(details.localPosition, boxSize),
                      child: Container(
                        key: _imageContainerKey,
                        color: theme.colorScheme.surfaceContainerHighest,
                        child: Stack(
                    children: [
                      Center(
                        child: _imageBytes == null
                            ? Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.add_photo_alternate,
                                    color: theme.colorScheme.primary,
                                    size: 64,
                                  ),
                                  const SizedBox(height: 16),
                                  Text(
                                    '点击选择图片',
                                    style: TextStyle(
                                      fontSize: 18,
                                      color: theme.colorScheme.primary,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    '支持点击或滑动实时取色',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: theme.colorScheme.onSurface.withOpacity(0.6),
                                    ),
                                  ),
                                ],
                              )
                            : Image.memory(
                                _imageBytes!,
                                fit: BoxFit.contain,
                              ),
                      ),
                      if (_tapPixel != null && _currentColor != null)
                        _buildColorIndicator(boxSize),
                      if (_loading)
                        Positioned.fill(
                          child: Container(
                            color: theme.colorScheme.surface.withOpacity(0.6),
                            child: const Center(
                              child: CircularProgressIndicator(),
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

              
              // 可拖动的底部信息面板（不偏移）
              if (_currentColor != null)
                NotificationListener<DraggableScrollableNotification>(
              onNotification: (notification) {
                // 更新sheet大小
                if (notification.extent != _sheetSize) {
                  setState(() {
                    _sheetSize = notification.extent;
                  });
                }
                // 当sheet被拖动时，阻止事件向上传递
                return true;
              },
              child: DraggableScrollableSheet(
                controller: _sheetController,
                initialChildSize: 0.08,
                minChildSize: 0.08,
                maxChildSize: 0.9,
                snap: true,
                snapSizes: const [0.08, 0.5],
                builder: (context, scrollController) => Container(
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.1),
                        blurRadius: 10,
                        offset: const Offset(0, -2),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      // Handle
                      GestureDetector(
                        onTap: () {
                          if (_sheetController.isAttached) {
                            final currentSize = _sheetController.size;
                            _sheetController.animateTo(
                              currentSize < 0.3 ? 0.5 : 0.08,
                              duration: const Duration(milliseconds: 300),
                              curve: Curves.easeOut,
                            );
                          }
                        },
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          color: Colors.transparent,
                          child: Center(
                            child: Container(
                              width: 40,
                              height: 4,
                              decoration: BoxDecoration(
                                color: theme.colorScheme.onSurface.withOpacity(0.3),
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                        ),
                      ),
                      // 内容
                      Expanded(
                        child: SingleChildScrollView(
                          controller: scrollController,
                          physics: const ClampingScrollPhysics(),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 左侧：微调控制
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text('精准微调', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                            const SizedBox(height: 8),
                            Material(
                              color: theme.colorScheme.primaryContainer,
                              borderRadius: BorderRadius.circular(8),
                              child: Stack(
                                children: [
                                  Positioned.fill(
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(8),
                                      onTap: () {},
                                    ),
                                  ),
                                  GestureDetector(
                                    behavior: HitTestBehavior.translucent,
                                    onTap: () => _adjustPixel(0, -1),
                                    onLongPressStart: (_) => _startContinuousMove(0, -1),
                                    onLongPressEnd: (_) => _stopContinuousMove(),
                                    child: Container(
                                      width: 40,
                                      height: 40,
                                      alignment: Alignment.center,
                                      child: const Icon(Icons.arrow_upward, size: 20),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Material(
                                  color: theme.colorScheme.primaryContainer,
                                  borderRadius: BorderRadius.circular(8),
                                  child: Stack(
                                    children: [
                                      Positioned.fill(
                                        child: InkWell(
                                          borderRadius: BorderRadius.circular(8),
                                          onTap: () {},
                                        ),
                                      ),
                                      GestureDetector(
                                        behavior: HitTestBehavior.translucent,
                                        onTap: () => _adjustPixel(-1, 0),
                                        onLongPressStart: (_) => _startContinuousMove(-1, 0),
                                        onLongPressEnd: (_) => _stopContinuousMove(),
                                        child: Container(
                                          width: 40,
                                          height: 40,
                                          alignment: Alignment.center,
                                          child: const Icon(Icons.arrow_back, size: 20),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Material(
                                  color: theme.colorScheme.primaryContainer,
                                  borderRadius: BorderRadius.circular(8),
                                  child: Stack(
                                    children: [
                                      Positioned.fill(
                                        child: InkWell(
                                          borderRadius: BorderRadius.circular(8),
                                          onTap: () {},
                                        ),
                                      ),
                                      GestureDetector(
                                        behavior: HitTestBehavior.translucent,
                                        onTap: () => _adjustPixel(1, 0),
                                        onLongPressStart: (_) => _startContinuousMove(1, 0),
                                        onLongPressEnd: (_) => _stopContinuousMove(),
                                        child: Container(
                                          width: 40,
                                          height: 40,
                                          alignment: Alignment.center,
                                          child: const Icon(Icons.arrow_forward, size: 20),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Material(
                              color: theme.colorScheme.primaryContainer,
                              borderRadius: BorderRadius.circular(8),
                              child: Stack(
                                children: [
                                  Positioned.fill(
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(8),
                                      onTap: () {},
                                    ),
                                  ),
                                  GestureDetector(
                                    behavior: HitTestBehavior.translucent,
                                    onTap: () => _adjustPixel(0, 1),
                                    onLongPressStart: (_) => _startContinuousMove(0, 1),
                                    onLongPressEnd: (_) => _stopContinuousMove(),
                                    child: Container(
                                      width: 40,
                                      height: 40,
                                      alignment: Alignment.center,
                                      child: const Icon(Icons.arrow_downward, size: 20),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                            // 保存按钮
                            ElevatedButton.icon(
                              onPressed: _currentColor == null ? null : _saveToHistory,
                              icon: const Icon(Icons.bookmark_add, size: 18),
                              label: const Text('保存', style: TextStyle(fontSize: 14)),
                              style: ElevatedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                minimumSize: const Size(84, 40),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(width: 16),
                        const VerticalDivider(width: 1),
                        const SizedBox(width: 16),
                        // 右侧：颜色信息
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // 颜色预览和像素位置
                              Row(
                                children: [
                                  Container(
                                    width: 50,
                                    height: 50,
                                    decoration: BoxDecoration(
                                      color: _currentColor,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: theme.dividerColor),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  if (_tapPixel != null)
                                    Text(
                                      '(${_tapPixel!.dx.toInt()}, ${_tapPixel!.dy.toInt()})',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              
                              // 多格式颜色显示
                              _buildColorFormat('HEX', _colorToHex(_currentColor!)),
                              const SizedBox(height: 4),
                              _buildColorFormat('RGB', _colorToRgb(_currentColor!)),
                              const SizedBox(height: 4),
                              _buildColorFormat('HSL', _colorToHsl(_currentColor!)),
                              const SizedBox(height: 4),
                              _buildColorFormat('HSV', _colorToHsv(_currentColor!)),
                            ],
                          ),
                        ),
                      ],
                    ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildColorIndicator(Size containerSize) {
    if (_tapPixel == null || _imageWidth == null || _imageHeight == null) {
      return const SizedBox.shrink();
    }
    
    final double imageWidth = _imageWidth!.toDouble();
    final double imageHeight = _imageHeight!.toDouble();
    final double scale = min(containerSize.width / imageWidth, containerSize.height / imageHeight);
    final double displayWidth = imageWidth * scale;
    final double displayHeight = imageHeight * scale;
    final double offsetX = (containerSize.width - displayWidth) / 2;
    final double offsetY = (containerSize.height - displayHeight) / 2;
    
    final displayX = offsetX + (_tapPixel!.dx * scale);
    final displayY = offsetY + (_tapPixel!.dy * scale);
    
    return Positioned(
      left: displayX - 20,
      top: displayY - 20,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: Colors.white,
            width: 3,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.3),
              blurRadius: 4,
            ),
          ],
        ),
        child: Center(
          child: Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _currentColor,
              border: Border.all(color: Colors.white, width: 2),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildColorFormat(String label, String value) {
    return Row(
      children: [
        SizedBox(
          width: 50,
          child: Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        Expanded(
          child: Text(value),
        ),
        IconButton(
          icon: const Icon(Icons.copy, size: 18),
          onPressed: () => _copyToClipboard(value, label),
          tooltip: '复制',
        ),
      ],
    );
  }
}

// 图片解码辅助函数
Map<String, dynamic> _decodeImageForSampler(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    throw Exception('无法解析图片');
  }
  
  final width = decoded.width;
  final height = decoded.height;
  final pixels = Uint8List(width * height * 4);
  
  int index = 0;
  for (int y = 0; y < height; y++) {
    for (int x = 0; x < width; x++) {
      final pixel = decoded.getPixel(x, y);
      pixels[index++] = img.getRed(pixel);
      pixels[index++] = img.getGreen(pixel);
      pixels[index++] = img.getBlue(pixel);
      pixels[index++] = img.getAlpha(pixel);
    }
  }
  
  return {
    'width': width,
    'height': height,
    'pixels': pixels,
  };
}
