import 'package:ar_furniture/models/itemModel.dart';
import 'package:ar_furniture/screens/arViewScreen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';

class ItemListScreen extends StatefulWidget {
  const ItemListScreen({super.key});

  @override
  State<ItemListScreen> createState() => _ItemListScreenState();
}

class _ItemListScreenState extends State<ItemListScreen> {
  final List<ItemModel> items = [
    ItemModel(
        'window 1',
        'window 1',
        'items/window1.png',
        12
    ),
    ItemModel(
        'window 2',
        'window 2',
        'items/window2.png',
        12
    ),
    ItemModel(
        'window 3',
        'window 3',
        'items/window3.png',
        12
    ),
    ItemModel(
        'House Window High Quality',
        'House Window High Quality',
        'items/House-Window-High-Quality.png',
        12
    ),
    ItemModel(
        'Modern Window',
        'Modern Window',
        'items/modern_window.png',
        12
    ),
    ItemModel(
        'Window For Home',
        'Window For Home',
        'items/window-for-home.png',
        12
    ),
    ItemModel(
        'Window White',
        'Window White',
        'items/window-white.png',
        12
    ),
    ItemModel(
        'Wooden Cabin Window',
        'Wooden Cabin Window',
        'items/wooden-cabin-window.png',
        12
    ),
    ItemModel(
        'Wooden Window',
        'Wooden Window',
        'items/wooden-window.png',
        12
    ),
  ];

  @override
  void initState() {
    super.initState();
    initialization();
  }

  void initialization() async {
    // This is where you can initialize the resources needed by your app while
    // the splash screen is displayed.  Remove the following example because
    // delaying the user experience is a bad design practice!
    // ignore_for_file: avoid_print
    print('ready in 3...');
    await Future.delayed(const Duration(seconds: 1));
    print('ready in 2...');
    await Future.delayed(const Duration(seconds: 1));
    print('ready in 1...');
    await Future.delayed(const Duration(seconds: 1));
    print('go!');
    FlutterNativeSplash.remove();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.red,
      body: SafeArea(
        child: Column(
          children: <Widget>[
            const SizedBox(
              height: 20,
            ),
            Padding(
              padding: const EdgeInsets.all(24),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.start,
                children: const <Widget>[
                  Text(
                    'AR',
                    style: TextStyle(fontSize: 48, color: Colors.white),
                  ),
                  Text(
                    'Furniture',
                    style: TextStyle(
                        fontSize: 38,
                        color: Colors.white,
                        fontWeight: FontWeight.w100),
                  ),
                  Text(
                    'App',
                    style: TextStyle(
                        fontSize: 38,
                        color: Colors.white,
                        fontWeight: FontWeight.w100),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(30),
                child: Container(
                  padding: const EdgeInsets.only(left: 20, right: 20, top: 6),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.only(
                        topRight: Radius.circular(30),
                        topLeft: Radius.circular(30)),
                  ),
                  child: ListView.separated(
                      itemBuilder: (BuildContext context, int index){
                        return GestureDetector(
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) =>
                                    ARViewScreen(itemImg: items[index].pic),
                              ),
                            );
                          },
                          child: Row(
                            children: <Widget>[
                              SizedBox(
                                width: 80,
                                height: 80,
                                child: Image.asset(items[index].pic, width: 60,),
                              ),
                              Expanded(
                                child: Column(
                                  children: <Widget>[
                                    Text(items[index].name, style: const TextStyle(fontSize: 16, color: Colors.black),),
                                    Text(items[index].detail, style: const TextStyle(fontSize: 10, color: Colors.black87),),
                                  ],
                                ),
                              ),
                              SizedBox(
                                width: 60,
                                child: Text(items[index].price.toString(), style: TextStyle(fontSize: 14, color: Colors.red),),
                              ),
                            ],
                          ),
                        );
                      },
                      separatorBuilder: (BuildContext context, int index) => Divider(),
                      itemCount: items.length
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
