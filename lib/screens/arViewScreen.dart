import 'dart:async';
import 'dart:developer';
import 'dart:io';
import 'dart:typed_data';

import 'package:ar_furniture/widgets/itemListView.dart';
import 'package:flutter/material.dart';
import 'package:arkit_plugin/arkit_plugin.dart';
import 'package:arcore_flutter_plus/arcore_flutter_plus.dart';
import 'package:vector_math/vector_math_64.dart' as vector;
import 'package:flutter/services.dart';
import 'dart:math' as math;
import 'dart:ui' as ui;


class ARViewScreen extends StatefulWidget {
  final String itemImg;
  ARViewScreen({Key? key, required this.itemImg}) : super(key: key);

  @override
  State<ARViewScreen> createState() => _ARViewScreenState();
}

class _ARViewScreenState extends State<ARViewScreen> {
  // Current Item
  late String currentItemImg;
  bool _canPlace = true;
  double _imgWidth = 1.0;
  double _imgHeight = 1.0;
  bool _isLoading = true;


  // iOS
  ARKitController? arKitController;
  Map<String, ARKitNode> nodes = {};

  // Android
  ArCoreController? arCoreController;
  Map<String, ArCoreNode> arCoreNodes = {};
  String? selectedNodeName;

  vector.Vector3? _initialScale;
  Map<String, vector.Vector3> _panStartNodePos = {};
  Map<String, vector.Vector2> _panStartGesturePos = {};
  Map<String, vector.Matrix4> _panStartCameraTransform = {};
  Map<String, vector.Vector3> _pinchStartNodeScale = {};

  // Adjustments for the selected node
  double _currentTiltHorizontal = 0.0;
  double _currentTiltVertical = 0.0;
  double _currentWidthScale = 1.0;
  bool _showAdjustmentPanel = false;

  @override
  void initState() {
    super.initState();
    currentItemImg = widget.itemImg;
    _updateItemDimensions(currentItemImg, shouldWait: true);
  }

Future<void> _updateItemDimensions(String assetPath, {bool shouldWait = false}) async {
  setState(() {
    _isLoading = true;
  });
  final ByteData data = await rootBundle.load(assetPath);
  final Uint8List bytes = data.buffer.asUint8List();
  final ui.Codec codec = await ui.instantiateImageCodec(bytes);
  final ui.FrameInfo fi = await codec.getNextFrame();
  
  // Wait for 10 seconds only if requested (usually only for first entrance)
  if (shouldWait) {
    await Future.delayed(const Duration(seconds: 5));
  }

  if (mounted) {
    setState(() {
      _imgWidth = fi.image.width.toDouble();
      _imgHeight = fi.image.height.toDouble();
      _isLoading = false;
    });
  }
}

  // iOS Handlers
  void whenARKitViewCreated(ARKitController controller) {
    arKitController = controller;
    arKitController!.onARTap = _onARTap;
    arKitController!.onNodeTap = (names) {
      if (names.isNotEmpty) {
        final name = names.first;
        if (nodes.containsKey(name)) {
          setState(() {
            selectedNodeName = name;
            _showAdjustmentPanel = true;
            // Initialize adjustments from current node state with safety clamping
            _currentTiltHorizontal = nodes[name]!.eulerAngles.y.clamp(-math.pi / 2, math.pi / 2);
            _currentTiltVertical = nodes[name]!.eulerAngles.x.clamp(-math.pi / 4, math.pi / 4);
            
            final s = nodes[name]!.scale;
            if (s.y != 0) {
              _currentWidthScale = (s.x / s.y).clamp(0.2, 2.0);
            } else {
              _currentWidthScale = 1.0;
            }
          });
          log('Selected iOS node: $name');
        }
      }
    };
    arKitController!.onNodePinch = (pinch) => _onPinchHandler(pinch);
    arKitController!.onNodePan = (pan) => _onPanHandler(pan);
    arKitController!.onNodeRotation = (rotation) => _onRotationHandler(rotation);
    arKitController!.onAddNodeForAnchor = _handleAddAnchor;
    arKitController!.onUpdateNodeForAnchor = _handleUpdateAnchor;
  }

  void _handleLongPressIOS(LongPressStartDetails details, BoxConstraints constraints) async {
    if (arKitController == null || nodes.isEmpty) return;

    final tapX = details.localPosition.dx;
    final tapY = details.localPosition.dy;

    String? closestNodeName;
    double minDistance = double.infinity;

    // Use a copy of keys to avoid concurrent modification if needed, 
    // though here we only remove after the loop.
    final nodeEntries = nodes.entries.toList();

    for (final entry in nodeEntries) {
      final nodePos = entry.value.position;
      final projected = await arKitController!.projectPoint(nodePos);

      if (projected != null) {
        // Calculate distance between tap and projected node position in screen space
        final dist = math.sqrt(math.pow(projected.x - tapX, 2) + math.pow(projected.y - tapY, 2));
        
        // 100 pixel threshold is reasonable for a window-sized object
        if (dist < minDistance && dist < 150) { 
          minDistance = dist;
          closestNodeName = entry.key;
        }
      }
    }

    if (closestNodeName != null) {
      arKitController!.remove(closestNodeName);
      nodes.remove(closestNodeName);
      log('Removed node: $closestNodeName via long press');
    }
  }

  void _onPinchHandler(List<ARKitNodePinchResult> pinch) {
    if (pinch.isEmpty) {
      _pinchStartNodeScale.clear();
      return;
    }

    for (final p in pinch) {
      final nodeName = p.nodeName;
      if (nodeName == null) continue;

      final node = nodes[nodeName];
      if (node != null) {
        if (!_pinchStartNodeScale.containsKey(nodeName)) {
          // Store the scale at the moment the pinch starts
          _pinchStartNodeScale[nodeName] = node.scale;
        }

        // Apply scale multiplicatively relative to the start of the gesture
        final startScale = _pinchStartNodeScale[nodeName]!;
        node.scale = startScale * p.scale;
      }
    }
  }

  void _onRotationHandler(List<ARKitNodeRotationResult> rotation) {
    // Rotation gesture disabled per user request
  }

  void _onPanHandler(List<ARKitNodePanResult> pan) async {
    if (pan.isEmpty) {
      _panStartNodePos.clear();
      _panStartGesturePos.clear();
      _panStartCameraTransform.clear();
      return;
    }

    // Cleanup nodes that are no longer being panned
    final currentPanNames = pan.map((p) => p.nodeName).toSet();
    _panStartNodePos.removeWhere((key, _) => !currentPanNames.contains(key));
    _panStartGesturePos.removeWhere((key, _) => !currentPanNames.contains(key));
    _panStartCameraTransform.removeWhere((key, _) => !currentPanNames.contains(key));

    for (final p in pan) {
      final nodeName = p.nodeName;
      if (nodeName == null) continue;
      
      final node = nodes[nodeName];
      if (node != null) {
        if (!_panStartNodePos.containsKey(nodeName)) {
          // Gesture Start: Capture initial positions and CAMERA perspective
          _panStartNodePos[nodeName] = node.position;
          _panStartGesturePos[nodeName] = p.translation;
          
          if (arKitController != null) {
            final camTransform = await arKitController!.pointOfViewTransform();
            if (camTransform != null) {
              _panStartCameraTransform[nodeName] = camTransform;
            }
          }
        } else {
          // Gesture Ongoing: Calculate absolute translation from start
          final startGesturePos = _panStartGesturePos[nodeName]!;
          final startNodePos = _panStartNodePos[nodeName]!;
          final camTransform = _panStartCameraTransform[nodeName];

          final totalDeltaX = p.translation.x - startGesturePos.x;
          final totalDeltaY = p.translation.y - startGesturePos.y;

          // Sensitivity set to 0.005 (best for mid-range placement e.g. 5-10m)
          final double sensitivity = 0.005;

          if (camTransform != null) {
            // Camera-Relative Movement Logic:
            // Extract "Right" and "Up" vectors from the camera matrix
            final right = vector.Vector3(
              camTransform.storage[0], 
              camTransform.storage[1], 
              camTransform.storage[2]
            );
            final up = vector.Vector3(
              camTransform.storage[4], 
              camTransform.storage[5], 
              camTransform.storage[6]
            );

            // Calculate movement vector in WORLD space relative to CAMERA view
            final moveRight = right * (totalDeltaX * sensitivity);
            final moveUp = up * (-totalDeltaY * sensitivity); // Negative because Y screen is inverted to 3D world up

            // Apply movement to the starting position
            node.position = startNodePos + moveRight + moveUp;
          } else {
            // Fallback to world-fixed movement if camera info is missing
            node.position = vector.Vector3(
              startNodePos.x + totalDeltaX * sensitivity,
              startNodePos.y - totalDeltaY * sensitivity,
              startNodePos.z,
            );
          }
        }
      }
    }
  }

  void _onARTap(List<ARKitTestResult> ar) {
    if (!_canPlace || _isLoading) return;

    final point = ar.firstWhere(
      (o) => o.type == ARKitHitTestResultType.featurePoint,
    );
    if (point != null) {
      _onARTapHandler(point);
    }
  }

  void _onARTapHandler(ARKitTestResult point) {
    final position = vector.Vector3(
      point.worldTransform.getColumn(3).x,
      point.worldTransform.getColumn(3).y,
      point.worldTransform.getColumn(3).z,
    );
    final material = ARKitMaterial(
      lightingModelName: ARKitLightingModel.lambert,
      diffuse: ARKitMaterialProperty.image(currentItemImg),
    );

    // Calculate physical size: 1 pixel = 1 millimeter
    final double boxWidth = _imgWidth / 1000.0;
    final double boxHeight = _imgHeight / 1000.0;


    final box = ARKitBox(
        materials: [material], width: boxWidth, height: boxHeight, length: 0);
    final node = ARKitNode(geometry: box, position: position);
    
    nodes[node.name] = node;
    arKitController!.add(node);
    
    setState(() {
      _canPlace = false;
    });
  }

  void _handleAddAnchor(ARKitAnchor anchor) {
    if (anchor is! ARKitBodyAnchor) {
      return;
    }
  }

  void _handleUpdateAnchor(ARKitAnchor anchor) {
    // This previously updated boxNode (the only node). 
    // For multi-node, we might want to skip auto-updating position to hand anchors 
    // unless a specific node is "attached" to the body.
  }

  // Android Handlers
  void _onArCoreViewCreated(ArCoreController controller) {
    arCoreController = controller;
    arCoreController!.onPlaneTap = _handleOnPlaneTap;
    arCoreController!.onNodeTap = (name) {
      if (arCoreNodes.containsKey(name)) {
        setState(() {
          selectedNodeName = name;
          _showAdjustmentPanel = true;
          // For Android, extracting current tilt from Quaternion is complex, 
          // so we'll just reset or track locally.
          _currentTiltHorizontal = 0.0; 
          _currentTiltVertical = 0.0;
          
          final s = arCoreNodes[name]!.scale?.value;
          if (s != null && s.y != 0) {
            _currentWidthScale = (s.x / s.y).clamp(0.2, 2.0);
          } else {
            _currentWidthScale = 1.0;
          }
        });
        log('Selected Android node: $name');
      }
    };
  }

  void _handleLongPressAndroid() {
    if (selectedNodeName != null) {
      arCoreController?.removeNode(nodeName: selectedNodeName!);
      arCoreNodes.remove(selectedNodeName);
      log('Removed node: $selectedNodeName');
      setState(() {
        selectedNodeName = null;
        _showAdjustmentPanel = false;
      });
    }
  }

  void _applyTiltHorizontal(double tiltAngle) {
    if (selectedNodeName == null) return;
    setState(() {
      _currentTiltHorizontal = tiltAngle;
    });

    if (Platform.isIOS && nodes.containsKey(selectedNodeName)) {
      final node = nodes[selectedNodeName];
      if (node != null) {
        node.eulerAngles = vector.Vector3(_currentTiltVertical, tiltAngle, node.eulerAngles.z);
      }
    } else if (Platform.isAndroid && arCoreNodes.containsKey(selectedNodeName)) {
      final node = arCoreNodes[selectedNodeName];
      if (node != null) {
        // Compose rotation: Y (Horizontal) * X (Vertical)
        final qY = vector.Quaternion.axisAngle(vector.Vector3(0, 1, 0), tiltAngle);
        final qX = vector.Quaternion.axisAngle(vector.Vector3(1, 0, 0), _currentTiltVertical);
        final q = qY * qX;
        node.rotation?.value = vector.Vector4(q.x, q.y, q.z, q.w);
      }
    }
  }

  void _applyTiltVertical(double tiltAngle) {
    if (selectedNodeName == null) return;
    setState(() {
      _currentTiltVertical = tiltAngle;
    });

    if (Platform.isIOS && nodes.containsKey(selectedNodeName)) {
      final node = nodes[selectedNodeName];
      if (node != null) {
        node.eulerAngles = vector.Vector3(tiltAngle, _currentTiltHorizontal, node.eulerAngles.z);
      }
    } else if (Platform.isAndroid && arCoreNodes.containsKey(selectedNodeName)) {
      final node = arCoreNodes[selectedNodeName];
      if (node != null) {
        // Compose rotation: Y (Horizontal) * X (Vertical)
        final qY = vector.Quaternion.axisAngle(vector.Vector3(0, 1, 0), _currentTiltHorizontal);
        final qX = vector.Quaternion.axisAngle(vector.Vector3(1, 0, 0), tiltAngle);
        final q = qY * qX;
        node.rotation?.value = vector.Vector4(q.x, q.y, q.z, q.w);
      }
    }
  }

  void _applyWidthScale(double widthScale) {
    if (selectedNodeName == null) return;
    setState(() {
      _currentWidthScale = widthScale;
    });

    if (Platform.isIOS && nodes.containsKey(selectedNodeName)) {
      final node = nodes[selectedNodeName];
      if (node != null) {
        // Adjust x scale relative to y scale (the current uniform scale)
        node.scale = vector.Vector3(node.scale.y * widthScale, node.scale.y, node.scale.z);
      }
    } else if (Platform.isAndroid && arCoreNodes.containsKey(selectedNodeName)) {
      final node = arCoreNodes[selectedNodeName];
      if (node != null) {
        final currentScale = node.scale?.value ?? vector.Vector3.all(1.0);
        node.scale?.value = vector.Vector3(currentScale.y * widthScale, currentScale.y, currentScale.z);
      }
    }
  }

  Future<void> _handleOnPlaneTap(List<ArCoreHitTestResult> hits) async {
    if (!_canPlace || _isLoading) return;

    if (hits.isNotEmpty) {
      final hit = hits.first;
      final position = hit.pose.translation;

      final ByteData data = await rootBundle.load(currentItemImg);
      final Uint8List bytes = data.buffer.asUint8List();

      // Calculate physical size: 1 pixel = 1 millimeter (ArCore uses centimeters)
      final double imageWidth = _imgWidth / 10.0;
      final double imageHeight = _imgHeight / 10.0;

      final node = ArCoreNode(
        image: ArCoreImage(
          bytes: bytes,
          width: imageWidth.toInt(),
          height: imageHeight.toInt(),
        ),
        position: position,
        rotation: hit.pose.rotation,
      );

      arCoreController!.addArCoreNodeWithAnchor(node);
      if (node.name != null) {
        arCoreNodes[node.name!] = node;
        selectedNodeName = node.name;
        setState(() {
          _canPlace = false;
        });
      }
    }
  }

  void _showItemList() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Container(
          height: MediaQuery.of(context).size.height * 0.6,
          child: ItemListView(
            onItemSelected: (item) {
              Navigator.pop(context);
              _updateItem(item.pic);
            },
          ),
        );
      },
    );
  }

  Future<void> _updateItem(String newImg) async {
    setState(() {
      currentItemImg = newImg;
      _canPlace = true;
      // Reset adjustments for the new item to ensure a fresh "good" start
      _currentTiltHorizontal = 0.0;
      _currentTiltVertical = 0.0;
      _currentWidthScale = 1.0;
      _showAdjustmentPanel = false;
    });
    await _updateItemDimensions(newImg);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('AR Furniture'),
        actions: [
          IconButton(
            onPressed: _showItemList,
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: Stack(
        children: [
          Platform.isAndroid
              ? GestureDetector(
                  onLongPress: _handleLongPressAndroid,
                  child: ArCoreView(
                    onArCoreViewCreated: _onArCoreViewCreated,
                    enableTapRecognizer: true,
                  ),
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    return GestureDetector(
                      onLongPressStart: (details) => _handleLongPressIOS(details, constraints),
                      child: ARKitSceneView(
                        onARKitViewCreated: whenARKitViewCreated,
                        enablePinchRecognizer: true,
                        enablePanRecognizer: true,
                        enableTapRecognizer: true,
                        enableRotationRecognizer: false,
                      ),
                    );
                  },
                ),
          if (_showAdjustmentPanel && selectedNodeName != null)
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.5),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                  boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 10)],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text("Adjust Selection", style: TextStyle(fontWeight: FontWeight.bold)),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => setState(() => _showAdjustmentPanel = false),
                        )
                      ],
                    ),
                    const Text("Tilt Horizontal (Angle)"),
                    Slider(
                      value: _currentTiltHorizontal,
                      min: -math.pi / 2, // 90 degrees horizontal tilt
                      max: math.pi / 2,
                      onChanged: _applyTiltHorizontal,
                    ),
                    const Text("Tilt Vertical (Angle)"),
                    Slider(
                      value: _currentTiltVertical,
                      min: -math.pi / 4, // 45 degrees vertical tilt
                      max: math.pi / 4,
                      onChanged: _applyTiltVertical,
                    ),
                    const Text("Width (Narrower/Wider)"),
                    Slider(
                      value: _currentWidthScale,
                      min: 0.2,
                      max: 2.0,
                      onChanged: _applyWidthScale,
                    ),
                  ],
                ),
              ),
            ),
          if (_isLoading)
            Positioned.fill(
              child: Opacity(
                opacity: 0.4,
                child: Container(
                  color: Colors.black,
                  child: const Center(
                    child: CircularProgressIndicator(color: Colors.white),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }



  @override
  void dispose() {
    arKitController?.dispose();
    arCoreController?.dispose();
    super.dispose();
  }
}
