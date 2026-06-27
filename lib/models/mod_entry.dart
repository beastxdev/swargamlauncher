class ModEntry {
  const ModEntry({
    required this.fileName,
    required this.enabled,
  });

  final String fileName;
  final bool enabled;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'fileName': fileName,
      'enabled': enabled,
    };
  }

  factory ModEntry.fromJson(Map<String, dynamic> json) {
    return ModEntry(
      fileName: (json['fileName'] ?? '').toString(),
      enabled: json['enabled'] != false,
    );
  }

  ModEntry copyWith({String? fileName, bool? enabled}) {
    return ModEntry(
      fileName: fileName ?? this.fileName,
      enabled: enabled ?? this.enabled,
    );
  }
}
