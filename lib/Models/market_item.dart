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
  final List<String> imageUrls;
  final String city;
  final bool isSold;
  final String status; // 'Available', 'Reserved', 'Sold Out'
  final DateTime createdAt;

  List<String> get allImages {
    if (imageUrls.isNotEmpty) return imageUrls;
    if (imageUrl != null && imageUrl!.isNotEmpty) return [imageUrl!];
    return const [];
  }

  bool get isSoldOut => isSold || status == 'Sold Out';
  bool get isDeleted => status == 'Deleted';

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
    List<String>? imageUrls,
    required this.city,
    this.isSold = false,
    String? status,
    required this.createdAt,
  }) : imageUrls = imageUrls ?? (imageUrl != null ? [imageUrl] : const []),
       status = (status != null && status.isNotEmpty)
           ? status
           : (isSold ? 'Sold Out' : 'Available');

  factory MarketItem.fromDoc(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    final primaryUrl = data['imageUrl'] as String?;
    final rawUrls = data['imageUrls'];
    final parsedUrls = rawUrls is List
        ? rawUrls
              .map((e) => e?.toString() ?? '')
              .where((e) => e.isNotEmpty)
              .toList()
        : (primaryUrl != null && primaryUrl.isNotEmpty
              ? <String>[primaryUrl]
              : <String>[]);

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
      imageUrl: primaryUrl ?? (parsedUrls.isNotEmpty ? parsedUrls.first : null),
      imageUrls: parsedUrls,
      city: (data['city'] ?? '').toString(),
      isSold: data['isSold'] ?? false,
      status: data['status']?.toString(),
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    final urls = allImages;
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
      'imageUrl': urls.isNotEmpty ? urls.first : imageUrl,
      'imageUrls': urls,
      'city': city,
      'isSold': isSold,
      'status': status,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }
}
