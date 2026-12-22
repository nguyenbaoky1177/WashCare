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
    return price
        .toStringAsFixed(0)
        .replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (match) => '.');
  }

  IconData get iconData {
    final text = '$name $category ${icon ?? ''}'.toLowerCase();
    if (text.contains('ủi') || text.contains('iron')) return Icons.iron;
    if (text.contains('giày') || text.contains('sneaker')) {
      return Icons.directions_walk;
    }
    if (text.contains('hấp') ||
        text.contains('vest') ||
        text.contains('suit')) {
      return Icons.dry_cleaning;
    }
    if (text.contains('chăn') || text.contains('mền') || text.contains('rèm')) {
      return Icons.bed_outlined;
    }
    return Icons.local_laundry_service;
  }
}
