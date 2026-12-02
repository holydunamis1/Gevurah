import 'dart:ui';

import '../core/catalog/cosmetics.dart';
import '../core/models/look.dart';
import 'components/boxer_art.dart';
import 'components/fighter.dart';

/// Turns the saved [Look] (cosmetic ids) into the colours the artist draws.
abstract final class LookMapper {
  static BoxerLook boxer(Look look, {bool gloveTrial = false}) {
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
