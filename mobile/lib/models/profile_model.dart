class ProfileModel {
  final String id;
  final String fullName;
  final String email;
  final String? phone;
  final String address;
  final String role;
  final DateTime? createdAt;

  const ProfileModel({
    required this.id,
    required this.fullName,
    this.email = '',
    this.phone,
    this.address = '',
    this.role = 'customer',
    this.createdAt,
  });

  factory ProfileModel.fromJson(Map<String, dynamic> json) {
    return ProfileModel(
      id: json['id']?.toString() ?? '',
      fullName: (json['fullName'] ?? json['full_name'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      phone: json['phone']?.toString(),
      address: (json['address'] ?? '').toString(),
      role: (json['role'] ?? 'customer').toString().toLowerCase(),
      createdAt: (json['createdAt'] ?? json['created_at']) != null
          ? DateTime.tryParse(
              (json['createdAt'] ?? json['created_at']).toString(),
            )?.toLocal()
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'fullName': fullName,
      'email': email,
      'phone': phone,
      'address': address,
      'role': role,
      if (createdAt != null) 'createdAt': createdAt!.toIso8601String(),
    };
  }

  ProfileModel copyWith({
    String? id,
    String? fullName,
    String? email,
    String? phone,
    String? address,
    String? role,
    DateTime? createdAt,
  }) {
    return ProfileModel(
      id: id ?? this.id,
      fullName: fullName ?? this.fullName,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      address: address ?? this.address,
      role: role ?? this.role,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  String get roleDisplayName => roleLabel();

  String roleLabel({bool english = false}) => switch (role.toLowerCase()) {
    'admin' => english ? 'Administrator' : 'Quản trị viên',
    'staff' => english ? 'Staff' : 'Nhân viên',
    _ => english ? 'Customer' : 'Khách hàng',
  };

  String displayName({bool english = false}) {
    final name = fullName.trim();
    return name.isEmpty ? roleLabel(english: english) : name;
  }

  String get formattedCreatedAt {
    if (createdAt == null) return 'Chưa có thông tin';
    final d = createdAt!;
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
  }
}
