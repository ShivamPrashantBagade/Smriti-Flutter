import 'package:flutter/material.dart';

import '../app.dart';
import '../core/content.dart';
import '../core/i18n.dart';
import '../core/store.dart';
import '../data/logic.dart';
import '../data/time.dart';
import 'kit.dart';
import 'theme.dart';

/// BapDada's teaching from the widget, with one step into practice.
class TeachingScreen extends StatefulWidget {
  const TeachingScreen(this.id, {super.key});
  final String? id;
  @override
  State<TeachingScreen> createState() => _TeachingScreenState();
}

class _TeachingScreenState extends State<TeachingScreen> {
  late String? _id = widget.id ?? Content.forHour(Clock.now())?.id;
  final _scroll = ScrollController();
  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }
  @override
  Widget build(BuildContext context) {
    final c = context.c, st = context.store.s, all = Content.teachings, ui = widgetState(st, Clock.now()), target = ui.target;
    if (all.isEmpty) return const Page1(bar: TopBar("BapDada's teaching"), children: []);
    final t = all.firstWhere((x) => x.id == _id, orElse: () => all.first);
    String second(Teaching x) => I18n.hindi ? x.en : x.hi;
    final others = [for (final x in all) if (x.id != t.id) x];
    return ColoredBox(color: c.canvas, child: Column(children: [
      const TopBar("BapDada's teaching"),
      Expanded(child: ListView.builder(controller: _scroll, padding: EdgeInsets.fromLTRB(20, 0, 20, 28 + MediaQuery.paddingOf(context).bottom), itemCount: others.length + 2, itemBuilder: (_, i) {
        if (i == 0) {
          return SCard(radius: 28, child: Column(children: [
            Image.asset('assets/yogi/${ui.mood.name}.webp', width: 150, height: 150), gapH(6), T(ui.status, Ty.label, c.inkMuted, align: TextAlign.center), gapH(18),
            T("BapDada's teaching", Ty.labelBold, c.goldInk), gapH(8), T(t.text, ts(26, 38, w5), c.ink, align: TextAlign.center, raw: true),
            if (second(t).isNotEmpty && second(t) != t.text) ...[gapH(10), T(second(t), Ty.body.copyWith(fontStyle: FontStyle.italic), c.inkMuted, align: TextAlign.center, raw: true)],
            if (t.source.isNotEmpty) ...[gapH(8), T(t.source, Ty.label, c.inkSubtle, align: TextAlign.center)],
            if (target != null) ...[
              gapH(20), SButton(ui.inProgress ? 'Back to your drill' : 'Begin ${target.name} · ${target.duration} min', () => beginDrill(context, target.id), large: true, icon: Icons.play_arrow_rounded), gapH(8),
              T(ui.inProgress ? 'Your drill is still running.' : 'Scheduled for ${fmtTime(target.minute)} · you can start it now.', Ty.label, c.inkMuted, align: TextAlign.center)],
          ]));
        }
        if (i == others.length + 1) {
          return Padding(padding: const EdgeInsets.only(top: 14), child: T("These lines give the meaning (${Content.teachingLabel}) of BapDada's teachings in the Avyakt Murlis, not exact quotes. "
              'A new one appears on the home-screen widget every hour.', Ty.label, c.inkSubtle));
        }
        final o = others[i - 1];
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (i == 1) const SectionLabel('More teachings') else gapH(10),
          Tap(radius: 20, color: c.surface, onTap: () { setState(() => _id = o.id); _scroll.animateTo(0, duration: const Duration(milliseconds: 400), curve: Curves.easeOut); }, child: Padding(padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [T(o.text, Ty.bodyLg, c.ink, raw: true),
                if (second(o).isNotEmpty && second(o) != o.text) Padding(padding: const EdgeInsets.only(top: 4), child: T(second(o), Ty.label, c.inkMuted, raw: true))]))),
        ]);
      })),
    ]));
  }
}
