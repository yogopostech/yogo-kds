// ── Item type — used for routing (which item types this screen shows) ──
// API shape: a plain string, e.g. "veg", "non veg", "drinks"
class ItemType {
  final String itemType;

  const ItemType(this.itemType);

  /// Reads one entry of the API list. Plain text is what the backend sends;
  /// an object { itemType } / { name } is accepted too.
  factory ItemType.fromJson(dynamic json) => ItemType(
    (json is Map ? (json['itemType'] ?? json['name'] ?? '') : json ?? '')
        .toString()
        .trim(),
  );

  /// Stable key for saving the on/off choice and for matching order items.
  String get key => normalize(itemType);

  /// Text shown in the UI — "non veg" → "Non Veg".
  String get label => itemType
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .map((w) => w[0].toUpperCase() + w.substring(1))
      .join(' ');

  /// Order items carry the item type as text, so names are compared
  /// ignoring case and surrounding spaces.
  static String normalize(String s) => s.trim().toLowerCase();
}
