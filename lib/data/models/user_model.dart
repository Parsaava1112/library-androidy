class UserModel {
  final int? id;
  final String username;
  final String name;
  final String? role;
  final String? avatarSeed;
  final String? avatarStyle;
  final String? avatarUrl;
  final String? bio;
  final String? themePreference;

  UserModel({
    this.id,
    required this.username,
    required this.name,
    this.role,
    this.avatarSeed,
    this.avatarStyle,
    this.avatarUrl,
    this.bio,
    this.themePreference,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'username': username,
        'name': name,
        'role': role,
        'avatar_seed': avatarSeed,
        'avatar_style': avatarStyle,
        'avatar_url': avatarUrl,
        'bio': bio,
        'theme_preference': themePreference,
      };

  factory UserModel.fromMap(Map<String, dynamic> map) => UserModel(
        id: map['id'] is int ? map['id'] as int : int.tryParse('${map['id']}'),
        username: (map['username'] ?? '').toString(),
        name: (map['name'] ?? map['username'] ?? 'کاربر').toString(),
        role: map['role']?.toString(),
        avatarSeed: map['avatar_seed']?.toString(),
        avatarStyle: map['avatar_style']?.toString(),
        avatarUrl: map['avatar_url']?.toString(),
        bio: map['bio']?.toString(),
        themePreference: map['theme_preference']?.toString(),
      );
}
