// lib/models/market_item.dart
import 'package:cloud_firestore/cloud_firestore.dart';

class MarketItem {
  final String id;
  final String sellerUid;
  final String sellerName;
  final String sellerGender;
  final String? sellerAvatar;
  final String title;
  final String description;
  final double price;
  final String category; // 'Furniture', 'Appliances', 'Kitchen', 'Electronics', 'Bedding', 'Other'
  final String condition; // 'Like New', 'Gently Used', 'Fair'
  final String? imageUrl;
  final String city;
  final bool isSold;
  final DateTime createdAt;

  MarketItem({
    required this.id,
    required this.sellerUid,
    required this.sellerName,
    required this.sellerGender,
    this.sellerAvatar,
    required this.title,
    required this.description,
    required this.price,
    required this.category,
    required this.condition,
    this.imageUrl,
    required this.city,
    this.isSold = false,
    required this.createdAt,
  });

  factory MarketItem.fromDoc(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    return MarketItem(
      id: doc.id,
      sellerUid: (data['sellerUid'] ?? '').toString(),
      sellerName: (data['sellerName'] ?? 'Roomie').toString(),
      sellerGender: (data['sellerGender'] ?? 'unspecified').toString(),
      sellerAvatar: data['sellerAvatar'] as String?,
      title: (data['title'] ?? '').toString(),
      description: (data['description'] ?? '').toString(),
      price: (data['price'] is int)
          ? (data['price'] as int).toDouble()
          : (data['price'] ?? 0.0),
      category: (data['category'] ?? 'Other').toString(),
      condition: (data['condition'] ?? 'Gently Used').toString(),
      imageUrl: data['imageUrl'] as String?,
      city: (data['city'] ?? '').toString(),
      isSold: data['isSold'] ?? false,
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'sellerUid': sellerUid,
      'sellerName': sellerName,
      'sellerGender': sellerGender,
      'sellerAvatar': sellerAvatar,
      'title': title,
      'description': description,
      'price': price,
      'category': category,
      'condition': condition,
      'imageUrl': imageUrl,
      'city': city,
      'isSold': isSold,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }
}
