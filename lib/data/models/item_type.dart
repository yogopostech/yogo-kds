class ItemType {
  final String itemType;
  const ItemType(this.itemType);

  factory ItemType.fromJson(dynamic json) => ItemType(
    (json is Map ? (json['itemType'] ?? json['name'] ?? '') : json ?? '')
        .toString()
        .trim(),
  );

  String get key => normalize(itemType);

  String get label => itemType
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .map((w) => w[0].toUpperCase() + w.substring(1))
      .join(' ');

  static String normalize(String s) => s.trim().toLowerCase();
}
