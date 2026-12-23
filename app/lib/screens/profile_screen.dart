import 'package:flutter/widgets.dart';

import '../core/catalog/cosmetics.dart';
import '../core/catalog/struggle_catalog.dart';
import '../core/logic/profile_rules.dart';
import '../core/models/look.dart';
import '../core/models/progress.dart';
import '../core/models/struggle_def.dart';
import '../game/components/boxer_art.dart';
import '../game/look_mapper.dart';
import '../game/stage3d.dart' show BoxerPreview3d, kRender3d;
import '../l10n/app_localizations.dart';
import '../l10n/l10n_helpers.dart';
import '../providers/app_providers.dart';
import '../providers/app_scope.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import '../widgets/app_row.dart';
import '../widgets/nav_bar.dart';
import '../widgets/screen_frame.dart';
import '../widgets/section_header.dart';
import 'parts/app_ad_slot.dart';

/// The boxer: level and experience, what the level gives, the look (gloves,
/// trunks, headband, emblem) and the records per opponent.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, required this.onBack});

  final VoidCallback onBack;

  static String _tenths(int tenths) => (tenths / 10).toStringAsFixed(1);

  static String _time(int seconds) => '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context);
    final AppProviders app = AppScope.of(context);
    final AppTheme theme = AppTheme.of(context);
    return ScreenFrame(
      navBar: NavBar(title: l.profileTitle, onBack: onBack, backLabel: l.commonBack),
      adSlot: const AppAdSlot(),
      child: ListenableBuilder(
        listenable: app.progress,
        builder: (BuildContext context, Widget? _) {
          final Progress p = app.progress.value.progress;
          final int level = ProfileRules.levelFor(p.xp);
          final bool top = level >= ProfileTuning.maxLevel;
          final Look worn = ProfileRules.wornLook(p);
          final List<MapEntry<String, BoutRecord>> records = <MapEntry<String, BoutRecord>>[
            for (final StruggleDef s in StruggleCatalog.all)
              if (p.bouts[s.id] != null && (p.bouts[s.id]!.bestScore > 0 || p.bouts[s.id]!.fastestKoSeconds > 0)) MapEntry<String, BoutRecord>(s.id, p.bouts[s.id]!),
          ];
          return ListView(
            padding: const EdgeInsets.all(Sp.lg),
            children: <Widget>[
              SizedBox(
                height: kRender3d ? 230 : 170,
                child: kRender3d
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(Radii.card),
                        child: BoxerPreview3d(look: LookMapper.boxer(worn), background: theme.palette.bgSecondary, fallback: CustomPaint(painter: _BoxerPreview(LookMapper.boxer(worn)))),
                      )
                    : CustomPaint(painter: _BoxerPreview(LookMapper.boxer(worn))),
              ),
              Text(l.profileLevel(level), style: theme.text.display, textAlign: TextAlign.center),
              const SizedBox(height: Sp.xs),
              Text(
                top ? l.profileMaxLevel : l.profileXpNext(ProfileRules.xpAt(level + 1) - p.xp, level + 1),
                style: theme.text.callout.copyWith(color: theme.palette.textSecondary),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: Sp.sm),
              _Bar(value: top ? 1 : ProfileRules.levelProgress(p.xp)),
              const SizedBox(height: Sp.md),
              Text(l.profilePower(_tenths(ProfileRules.punchTenths(level))), style: theme.text.body, textAlign: TextAlign.center),
              Text(l.profileGuard(_tenths(ProfileRules.guardTenths(level))), style: theme.text.body, textAlign: TextAlign.center),
              SectionHeader(l.profileLook),
              for (final CosmeticSlot slot in CosmeticSlot.values) ...<Widget>[
                _SlotPicker(
                  title: _slotName(l, slot),
                  items: CosmeticCatalog.forSlot(slot),
                  worn: _wornId(worn, slot),
                  progress: p,
                  onPick: (String id) => app.progress.setLook(_with(worn, slot, id)),
                ),
                const SizedBox(height: Sp.sm),
              ],
              SectionHeader(l.profileRecords),
              if (records.isEmpty)
                Text(l.profileNoRecords, style: theme.text.callout.copyWith(color: theme.palette.textSecondary))
              else
                for (final MapEntry<String, BoutRecord> r in records)
                  AppRow(
                    label: l.struggleName(r.key),
                    value: <String>[
                      if (r.value.bestScore > 0) l.profileRecordRow(r.value.bestScore),
                      if (r.value.fastestKoSeconds > 0) l.profileRecordKo(_time(r.value.fastestKoSeconds)),
                    ].join(' · '),
                    showChevron: false,
                  ),
            ],
          );
        },
      ),
    );
  }

  static String _slotName(AppLocalizations l, CosmeticSlot s) => switch (s) {
        CosmeticSlot.glove => l.profileSlotGlove,
        CosmeticSlot.trunks => l.profileSlotTrunks,
        CosmeticSlot.band => l.profileSlotBand,
        CosmeticSlot.emblem => l.profileSlotEmblem,
      };

  static String _wornId(Look look, CosmeticSlot s) => switch (s) {
        CosmeticSlot.glove => look.glove,
        CosmeticSlot.trunks => look.trunks,
        CosmeticSlot.band => look.band,
        CosmeticSlot.emblem => look.emblem,
      };

  static Look _with(Look look, CosmeticSlot s, String id) => switch (s) {
        CosmeticSlot.glove => look.copyWith(glove: id),
        CosmeticSlot.trunks => look.copyWith(trunks: id),
        CosmeticSlot.band => look.copyWith(band: id),
        CosmeticSlot.emblem => look.copyWith(emblem: id),
      };
}

class _Bar extends StatelessWidget {
  const _Bar({required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    final AppTheme theme = AppTheme.of(context);
    return Container(
      height: 10,
      decoration: BoxDecoration(color: theme.palette.textSecondary.withValues(alpha: 0.25), borderRadius: BorderRadius.circular(5)),
      alignment: Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: value.clamp(0.0, 1.0),
        child: DecoratedBox(decoration: BoxDecoration(color: theme.palette.accent, borderRadius: BorderRadius.circular(5))),
      ),
    );
  }
}

/// One slot: a row of swatches. A locked one shows what unlocks it.
class _SlotPicker extends StatelessWidget {
  const _SlotPicker({required this.title, required this.items, required this.worn, required this.progress, required this.onPick});

  final String title;
  final List<CosmeticDef> items;
  final String worn;
  final Progress progress;
  final ValueChanged<String> onPick;

  String _need(AppLocalizations l, CosmeticDef c) => switch (c.unlock) {
        UnlockKind.stars => l.profileUnlockStars(c.needStars),
        UnlockKind.achievement => l.profileUnlockAchievement,
        UnlockKind.boss => l.profileUnlockBoss,
        _ => '',
      };

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context);
    final AppTheme theme = AppTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(title, style: theme.text.callout.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: Sp.xs),
        Wrap(
          spacing: Sp.sm,
          runSpacing: Sp.sm,
          children: <Widget>[
            for (final CosmeticDef c in items)
              _Swatch(
                key: ValueKey<String>('cosmetic-${c.id}'),
                label: l.cosmeticName(c.id),
                note: ProfileRules.isUnlocked(c, progress) ? null : _need(l, c),
                color: Color(c.colorValue),
                selected: c.id == worn || (worn.isEmpty && (c.id == 'glove_red' || c.id == 'trunks_gold' || c.id == 'band_none' || c.id == 'emblem_none')),
                onTap: ProfileRules.isUnlocked(c, progress) ? () => onPick(c.id) : null,
              ),
          ],
        ),
      ],
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({super.key, required this.label, required this.note, required this.color, required this.selected, required this.onTap});

  final String label;
  final String? note;
  final Color color;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final AppTheme theme = AppTheme.of(context);
    final bool locked = onTap == null;
    return Semantics(
      button: true,
      selected: selected,
      enabled: !locked,
      label: note == null ? label : '$label, $note',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 96,
          padding: const EdgeInsets.all(Sp.sm),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: selected ? theme.palette.accent : theme.palette.textSecondary.withValues(alpha: 0.35), width: selected ? 3 : 1),
          ),
          child: Column(
            children: <Widget>[
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(color: locked ? color.withValues(alpha: 0.3) : color, shape: BoxShape.circle, border: Border.all(color: theme.palette.textSecondary.withValues(alpha: 0.5))),
              ),
              const SizedBox(height: Sp.xs),
              Text(label, style: theme.text.caption, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis),
              if (note != null) Text(note!, style: theme.text.caption.copyWith(color: theme.palette.textSecondary), textAlign: TextAlign.center, maxLines: 2),
            ],
          ),
        ),
      ),
    );
  }
}

class _BoxerPreview extends CustomPainter {
  _BoxerPreview(this.look);

  final BoxerLook look;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(size.width / 2 - 20, size.height - 6);
    BoxerArt.paint(canvas, look, const BoxerPose(), size.height * 0.95);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BoxerPreview old) => old.look != look;
}
