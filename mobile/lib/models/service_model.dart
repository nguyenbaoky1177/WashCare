import '../core/format.dart';

import 'package:flutter/material.dart';

class ServiceModel {
  final int id;
  final String name;
  final String category;
  final String description;
  final double price;
  final String unit;
  final int estimatedHours;
  final String? icon;
  final String? imageUrl;
  final bool isActive;

  const ServiceModel({
    required this.id,
    required this.name,
    this.category = '',
    this.description = '',
    required this.price,
    this.unit = 'kg',
    this.estimatedHours = 24,
    this.icon,
    this.imageUrl,
    this.isActive = true,
  });

  factory ServiceModel.fromJson(Map<String, dynamic> json) {
    return ServiceModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString() ?? '',
      category: json['category']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      price: double.tryParse(json['price']?.toString() ?? '') ?? 0.0,
      unit: json['unit']?.toString() ?? 'kg',
      estimatedHours:
          (json['estimatedHours'] as num?)?.toInt() ??
          (json['estimated_hours'] as num?)?.toInt() ??
          24,
      icon: json['icon']?.toString(),
      imageUrl: (json['imageUrl'] ?? json['image_url'])?.toString(),
      isActive: (json['isActive'] ?? json['is_active']) as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'category': category,
      'description': description,
      'price': price,
      'unit': unit,
      'estimatedHours': estimatedHours,
      'icon': icon,
      'imageUrl': imageUrl,
      'isActive': isActive,
    };
  }

  String get formattedPrice {
    return formatVnd(price, unit: false);
  }

  /// Ảnh dịch vụ trên máy chủ là SVG (app không hiển thị SVG), nên chọn icon theo loại đồ.
  IconData get iconData {
    final text = '$name $category'.toLowerCase();
    bool has(List<String> words) => words.any(text.contains);
    if (has(['giày da', 'da lộn'])) return Icons.workspace_premium_outlined;
    if (has(['giày', 'sneaker'])) return Icons.cleaning_services_outlined;
    if (has(['gấu bông', 'thú bông'])) return Icons.pets_outlined;
    if (has(['chăn', 'mền', 'rèm', 'ga '])) return Icons.bed_outlined;
    if (has(['ủi', 'iron'])) return Icons.iron_outlined;
    if (has(['vest', 'suit'])) return Icons.dry_cleaning_outlined;
    if (has(['len', 'lụa'])) return Icons.spa_outlined;
    if (has(['áo dài', 'đầm', 'hấp'])) {
      return Icons.checkroom_outlined;
    }
    if (has(['hỏa tốc', 'nhanh', 'gấp'])) return Icons.bolt_outlined;
    return Icons.local_laundry_service_outlined;
  }
}
