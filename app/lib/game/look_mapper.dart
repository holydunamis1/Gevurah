import 'dart:ui';

import '../core/catalog/cosmetics.dart';
import '../core/models/look.dart';
import 'components/boxer_art.dart';
import 'components/fighter.dart';

/// Turns the saved [Look] (cosmetic ids) into the colours the artist draws.
abstract final class LookMapper {
  /// Test builds only: wear this band / emblem whatever the saved look says.
  static const String _testBand = String.fromEnvironment('TEST_BAND');
  static const String _testEmblem = String.fromEnvironment('TEST_EMBLEM');

  static BoxerLook boxer(Look look, {bool gloveTrial = false}) {
    if (_testBand.isNotEmpty || _testEmblem.isNotEmpty) {
      look = look.copyWith(band: _testBand.isEmpty ? look.band : _testBand, emblem: _testEmblem.isEmpty ? look.emblem : _testEmblem);
    }
    BoxerLook out = Fighter.standardLook;
    final CosmeticDef? glove = CosmeticCatalog.byId(gloveTrial ? CosmeticCatalog.trialGlove : look.glove);
    if (glove != null) {
      out = out.copyWith(glove: Color(glove.colorValue));
    }
    final CosmeticDef? trunks = CosmeticCatalog.byId(look.trunks);
    if (trunks != null) {
      out = out.copyWith(trunks: Color(trunks.colorValue));
    }
    final CosmeticDef? band = CosmeticCatalog.byId(look.band);
    if (band != null) {
      out = band.id == 'band_none' ? out.copyWith(clearHeadband: true) : out.copyWith(headband: Color(band.colorValue));
    }
    final CosmeticDef? emblem = CosmeticCatalog.byId(look.emblem);
    if (emblem != null && emblem.id != 'emblem_none') {
      out = out.copyWith(emblem: emblem.id.substring('emblem_'.length), emblemColor: Color(emblem.colorValue));
    }
    return out;
  }
}
