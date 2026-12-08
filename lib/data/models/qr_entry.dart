enum EntryKind { created, scanned, fixed }

/// One row of history: a QR code that was created, scanned or repaired.
class QrEntry {
  const QrEntry({
    required this.id,
    required this.kind,
    required this.format,
    required this.content,
    required this.label,
    required this.createdAt,
    this.favorite = false,
  });

  final String id;
  final EntryKind kind;

  /// Human readable source, e.g. "Text", "Wi-Fi", "Scanned".
  final String format;

  /// The raw string encoded in (or decoded from) the QR code.
  final String content;

  /// Short display title.
  final String label;
  final DateTime createdAt;
  final bool favorite;

  QrEntry copyWith({bool? favorite, String? label}) => QrEntry(
        id: id,
        kind: kind,
        format: format,
        content: content,
        label: label ?? this.label,
        createdAt: createdAt,
        favorite: favorite ?? this.favorite,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind.name,
        'format': format,
        'content': content,
        'label': label,
        'createdAt': createdAt.toIso8601String(),
        'favorite': favorite,
      };

  factory QrEntry.fromJson(Map<String, dynamic> json) => QrEntry(
        id: json['id'] as String,
        kind: EntryKind.values.firstWhere(
          (k) => k.name == json['kind'],
          orElse: () => EntryKind.created,
        ),
        format: json['format'] as String? ?? 'Text',
        content: json['content'] as String? ?? '',
        label: json['label'] as String? ?? '',
        createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ?? DateTime.now(),
        favorite: json['favorite'] as bool? ?? false,
      );
}
