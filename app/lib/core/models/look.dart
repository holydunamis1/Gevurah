/// What the player's boxer wears: one cosmetic id per slot ("" is the default).
class Look {
  const Look({this.glove = '', this.trunks = '', this.band = '', this.emblem = ''});

  const Look.standard() : this();

  factory Look.fromJson(Map<String, Object?> json) => Look(
        glove: json['glove'] is String ? json['glove']! as String : '',
        trunks: json['trunks'] is String ? json['trunks']! as String : '',
        band: json['band'] is String ? json['band']! as String : '',
        emblem: json['emblem'] is String ? json['emblem']! as String : '',
      );

  final String glove;
  final String trunks;
  final String band;
  final String emblem;

  Look copyWith({String? glove, String? trunks, String? band, String? emblem}) =>
      Look(glove: glove ?? this.glove, trunks: trunks ?? this.trunks, band: band ?? this.band, emblem: emblem ?? this.emblem);

  Map<String, Object?> toJson() => <String, Object?>{'glove': glove, 'trunks': trunks, 'band': band, 'emblem': emblem};

  @override
  bool operator ==(Object other) => other is Look && other.glove == glove && other.trunks == trunks && other.band == band && other.emblem == emblem;

  @override
  int get hashCode => Object.hash(glove, trunks, band, emblem);
}
