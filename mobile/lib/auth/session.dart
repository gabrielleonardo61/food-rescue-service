enum UserRole { customer, merchant, driver }

class User {
  const User({
    required this.id,
    required this.nama,
    required this.email,
    required this.role,
    this.statusAkun = 'aktif',
  });

  factory User.fromJson(Map<String, dynamic> json) => User(
    id: json['id'] as int,
    nama: json['nama'] as String,
    email: json['email'] as String,
    role: UserRole.values.byName(json['role'] as String),
    statusAkun: json['status_akun'] as String? ?? 'aktif',
  );

  final int id;
  final String nama;
  final String email;
  final UserRole role;

  /// 'aktif', 'ditolak', atau 'belum_mendaftar' (merchant dan driver).
  final String statusAkun;

  User denganStatus(String status) => User(
    id: id,
    nama: nama,
    email: email,
    role: role,
    statusAkun: status,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'nama': nama,
    'email': email,
    'role': role.name,
    'status_akun': statusAkun,
  };
}

class Session {
  const Session({required this.token, required this.user});

  factory Session.fromJson(Map<String, dynamic> json) => Session(
    token: json['token'] as String,
    user: User.fromJson(json['user'] as Map<String, dynamic>),
  );

  final String token;
  final User user;

  Map<String, dynamic> toJson() => {'token': token, 'user': user.toJson()};
}
