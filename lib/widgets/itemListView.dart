import 'package:ar_furniture/constants/items.dart';
import 'package:ar_furniture/models/itemModel.dart';
import 'package:flutter/material.dart';

class ItemListView extends StatelessWidget {
  final Function(ItemModel) onItemSelected;

  const ItemListView({super.key, required this.onItemSelected});

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: 10),
      itemBuilder: (BuildContext context, int index) {
        final item = furnitureItems[index];
        return GestureDetector(
          onTap: () => onItemSelected(item),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: Colors.transparent, // Ensure the whole row is tappable
            child: Row(
              children: <Widget>[
                SizedBox(
                  width: 80,
                  height: 80,
                  child: Image.asset(item.pic, width: 60),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        item.name,
                        style: const TextStyle(fontSize: 16, color: Colors.black, fontWeight: FontWeight.bold),
                      ),
                      Text(
                        item.detail,
                        style: const TextStyle(fontSize: 12, color: Colors.black87),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  width: 60,
                  child: Text(
                    "\$${item.price}",
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontSize: 14, color: Colors.red, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),
        );
      },
      separatorBuilder: (BuildContext context, int index) => const Divider(),
      itemCount: furnitureItems.length,
    );
  }
}
