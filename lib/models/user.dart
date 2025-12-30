class User {
  const User({required this.id, required this.name, required this.email});

  final int id;
  final String name;
  final String email;

  static User fromJson(Map<String, dynamic> json) {
    return User(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: (json['name'] as String?) ?? '',
      email: (json['email'] as String?) ?? '',
    );
  }
}
