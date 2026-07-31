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

class ARViewScreen extends StatefulWidget {
  final String itemImg;
  ARViewScreen({Key? key, required this.itemImg}) : super(key: key);

  @override
  State<ARViewScreen> createState() => _ARViewScreenState();
}

class _ARViewScreenState extends State<ARViewScreen> {
  // Current Item
  late String currentItemImg;

  // iOS
  ARKitController? arKitController;
  ARKitNode? boxNode;

  // Android
  ArCoreController? arCoreController;
  ArCoreNode? arCoreNode;

  bool isFirst = true;
  vector.Vector3? _initialScale;

  @override
  void initState() {
    super.initState();
    currentItemImg = widget.itemImg;
  }

  // iOS Handlers
  void whenARKitViewCreated(ARKitController controller) {
    arKitController = controller;
    arKitController!.onARTap = _onARTap;
    arKitController!.onNodePinch = (pinch) => _onPinchHandler(pinch);
    arKitController!.onNodePan = (pan) => _onPanHandler(pan);
    arKitController!.onNodeRotation = (rotation) => _onRotationHandler(rotation);
    arKitController!.onAddNodeForAnchor = _handleAddAnchor;
    arKitController!.onUpdateNodeForAnchor = _handleUpdateAnchor;
  }

  void _onPinchHandler(List<ARKitNodePinchResult> pinch) {
    final pinchNode = pinch.firstWhere((e) => e.nodeName == boxNode?.name);
    if (pinchNode != null) {
      final scale = vector.Vector3.all(pinchNode.scale);
      boxNode?.scale = scale;
    }
  }

  void _handleAddAnchor(ARKitAnchor anchor) {
    if (anchor is! ARKitBodyAnchor) {
      return;
    }
  }

  void _onRotationHandler(List<ARKitNodeRotationResult> rotation) {
    final rotationNode = rotation.firstWhere((e) => e.nodeName == boxNode?.name);
    if (rotationNode != null) {
      final newRotation = boxNode?.eulerAngles ??
          vector.Vector3.zero() + vector.Vector3.all(rotationNode.rotation);
      boxNode?.eulerAngles = newRotation;
    }
  }

  void _handleUpdateAnchor(ARKitAnchor anchor) {
    if (anchor is ARKitBodyAnchor && mounted) {
      final transform = anchor.skeleton.modelTransformsFor(ARKitSkeletonJointName.leftHand)!;
      final position = vector.Vector3(transform.getColumn(3).x,
          transform.getColumn(3).y, transform.getColumn(3).z);
      boxNode?.position = position;
    }
  }

  void _onPanHandler(List<ARKitNodePanResult> pan) {
    final panNode = pan.firstWhere((e) => e.nodeName == boxNode?.name);
    if (panNode != null) {
      final old = boxNode?.eulerAngles;
      final newAngleX = panNode.translation.x * math.pi / 180;
      boxNode?.eulerAngles = vector.Vector3(newAngleX, old?.y ?? 0, old?.z ?? 0);
    }
  }

  void _onARTap(List<ARKitTestResult> ar) {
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

    if (isFirst) {
      final box = ARKitBox(
          materials: [material], width: 0.5, height: 0.5, length: 0);
      final node = ARKitNode(geometry: box, position: position);
      boxNode = node;
      arKitController!.add(node);
      isFirst = false;
    } else {
      boxNode?.position = position;
    }
  }

  // Android Handlers
  void _onArCoreViewCreated(ArCoreController controller) {
    arCoreController = controller;
    arCoreController!.onPlaneTap = _handleOnPlaneTap;
  }

  Future<void> _handleOnPlaneTap(List<ArCoreHitTestResult> hits) async {
    if (hits.isNotEmpty) {
      final hit = hits.first;
      final position = hit.pose.translation;

      if (isFirst) {
        final ByteData data = await rootBundle.load(currentItemImg);
        final Uint8List bytes = data.buffer.asUint8List();

        final arCoreImage = ArCoreImage(
          bytes: bytes,
          width: 50, // 50cm = 0.5m
          height: 50,
        );

        final node = ArCoreNode(
          image: arCoreImage,
          position: position,
          rotation: hit.pose.rotation,
        );

        arCoreController!.addArCoreNodeWithAnchor(node);
        arCoreNode = node;
        isFirst = false;
      } else {
        // NOTE: arcore_flutter_plus: 1.0.2 does not support manual hitTest for drag-to-move.
        // We use onPlaneTap to reposition the object on Android.
        arCoreNode?.position?.value = position;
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
    });

    if (!isFirst) {
      if (Platform.isIOS && arKitController != null && boxNode != null) {
        final material = ARKitMaterial(
          lightingModelName: ARKitLightingModel.lambert,
          diffuse: ARKitMaterialProperty.image(currentItemImg),
        );
        // We use the update method to change the materials of the existing node
        arKitController!.update(boxNode!.name, materials: [material]);
      } else if (Platform.isAndroid && arCoreController != null && arCoreNode != null) {
        // For Android, arcore_flutter_plus doesn't support updating the image of an existing node.
        // We need to remove the old node and add a new one at the same position.
        final position = arCoreNode!.position?.value ?? vector.Vector3.zero();
        final rotation = arCoreNode!.rotation?.value ?? vector.Vector4.zero();
        final name = arCoreNode!.name;

        if (name != null) {
          await arCoreController!.removeNode(nodeName: name);
        }

        final ByteData data = await rootBundle.load(currentItemImg);
        final Uint8List bytes = data.buffer.asUint8List();

        final arCoreImage = ArCoreImage(
          bytes: bytes,
          width: 50,
          height: 50,
        );

        final newNode = ArCoreNode(
          image: arCoreImage,
          position: position,
          rotation: rotation,
        );

        await arCoreController!.addArCoreNodeWithAnchor(newNode);
        arCoreNode = newNode;
      }
    }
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
      body: Platform.isAndroid
          ? ArCoreView(
              onArCoreViewCreated: _onArCoreViewCreated,
              enableTapRecognizer: true,
            )
          : LayoutBuilder(
              builder: (context, constraints) {
                return GestureDetector(
                  onScaleStart: (details) {
                    if (boxNode != null) {
                      _initialScale = boxNode!.scale;
                    }
                  },
                  onScaleUpdate: (details) {
                    if (boxNode != null && arKitController != null) {
                      if (details.pointerCount == 1) {
                        final x =
                            details.localFocalPoint.dx / constraints.maxWidth;
                        final y =
                            details.localFocalPoint.dy / constraints.maxHeight;
                        arKitController!
                            .performHitTest(x: x, y: y)
                            .then((results) {
                          final featurePoint = results
                              .cast<ARKitTestResult?>()
                              .firstWhere(
                                (r) =>
                                    r?.type ==
                                    ARKitHitTestResultType.featurePoint,
                                orElse: () => null,
                              );
                          if (featurePoint != null) {
                            final position = vector.Vector3(
                              featurePoint.worldTransform.getColumn(3).x,
                              featurePoint.worldTransform.getColumn(3).y,
                              featurePoint.worldTransform.getColumn(3).z,
                            );
                            boxNode!.position = position;
                          }
                        });
                      } else if (details.pointerCount == 2 &&
                          _initialScale != null) {
                        boxNode!.scale = _initialScale! * details.scale;
                      }
                    }
                  },
                  child: ARKitSceneView(
                    onARKitViewCreated: whenARKitViewCreated,
                    enablePinchRecognizer: false,
                    enablePanRecognizer: true,
                    enableTapRecognizer: true,
                    enableRotationRecognizer: true,
                    //showFeaturePoints: true,
                  ),
                );
              },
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
