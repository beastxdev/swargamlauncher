class ServerEntry {
  const ServerEntry({
    required this.name,
    required this.host,
    required this.port,
    this.favorite = false,
  });

  final String name;
  final String host;
  final int port;
  final bool favorite;

  String get address => '$host:$port';

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'name': name,
      'host': host,
      'port': port,
      'favorite': favorite,
    };
  }

  factory ServerEntry.fromJson(Map<String, dynamic> json) {
    return ServerEntry(
      name: (json['name'] ?? '').toString(),
      host: (json['host'] ?? '').toString(),
      port: (json['port'] as num?)?.toInt() ?? 25565,
      favorite: json['favorite'] == true,
    );
  }

  ServerEntry copyWith({
    String? name,
    String? host,
    int? port,
    bool? favorite,
  }) {
    return ServerEntry(
      name: name ?? this.name,
      host: host ?? this.host,
      port: port ?? this.port,
      favorite: favorite ?? this.favorite,
    );
  }
}
