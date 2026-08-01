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
  Map<String, ARKitNode> nodes = {};

  // Android
  ArCoreController? arCoreController;
  Map<String, ArCoreNode> arCoreNodes = {};
  String? selectedNodeName;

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
    for (final p in pinch) {
      final node = nodes[p.nodeName];
      if (node != null) {
        node.scale = vector.Vector3.all(p.scale);
      }
    }
  }

  void _onRotationHandler(List<ARKitNodeRotationResult> rotation) {
    for (final r in rotation) {
      final node = nodes[r.nodeName];
      if (node != null) {
        // Apply rotation to the specific node
        final newRotation = node.eulerAngles + vector.Vector3(0, r.rotation, 0);
        node.eulerAngles = newRotation;
      }
    }
  }

  void _onPanHandler(List<ARKitNodePanResult> pan) {
    for (final p in pan) {
      final node = nodes[p.nodeName];
      if (node != null) {
        // Basic translation based on pan
        // Vector2 translation has x and y. 
        // We map y to the z-axis (depth) for movement in AR space.
        final oldPos = node.position;
        node.position = vector.Vector3(
          oldPos.x + p.translation.x * 0.0001,
          oldPos.y - p.translation.y * 0.0001,
          oldPos.z ,
        );
      }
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

    final box = ARKitBox(
        materials: [material], width: 0.5, height: 0.5, length: 0);
    final node = ARKitNode(geometry: box, position: position);
    
    nodes[node.name] = node;
    arKitController!.add(node);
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
      setState(() {
        selectedNodeName = name;
      });
      log('Selected node: $name');
    };
  }

  Future<void> _handleOnPlaneTap(List<ArCoreHitTestResult> hits) async {
    if (hits.isNotEmpty) {
      final hit = hits.first;
      final position = hit.pose.translation;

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
      if (node.name != null) {
        arCoreNodes[node.name!] = node;
        selectedNodeName = node.name;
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
    // In multi-node mode, selecting a new item just changes what will be placed NEXT.
    // We don't update existing nodes here to allow different windows to coexist.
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
          : ARKitSceneView(
              onARKitViewCreated: whenARKitViewCreated,
              enablePinchRecognizer: true,
              enablePanRecognizer: true,
              enableTapRecognizer: true,
              enableRotationRecognizer: false,
              //showFeaturePoints: true,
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
