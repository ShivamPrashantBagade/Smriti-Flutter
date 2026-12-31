import 'package:flutter/material.dart';

import '../core/i18n.dart';
import '../core/store.dart';
import '../data/master_off.dart';
import '../data/models.dart';
import '../data/time.dart';
import 'kit.dart';
import 'theme.dart';

/// [tpl] with {1}, {2} filled in bold ink.
Widget _boldFill(String tpl, List<String> args, TextStyle st, Color ink) {
  final spans = <TextSpan>[];
  var i = 0;
  for (final m in RegExp(r'\{(\d)\}').allMatches(tpl)) {
    spans.add(TextSpan(text: tpl.substring(i, m.start)));
    spans.add(TextSpan(text: args[int.parse(m[1]!) - 1], style: TextStyle(color: ink, fontWeight: w6)));
    i = m.end;
  }
  spans.add(TextSpan(text: tpl.substring(i)));
  return Text.rich(TextSpan(children: spans), style: st.copyWith(color: ink.withValues(alpha: .85)));
}

/// The Master Off card on Today, there for as long as Master Off is on or scheduled. Not golden: gold is kept for praise.
class MasterOffCard extends StatelessWidget {
  const MasterOffCard(this.m, this.onChange, {super.key});
  final MasterOff m;
  final VoidCallback onChange;
  @override
  Widget build(BuildContext context) {
    final c = context.c, s = context.readStore, sched = m.isScheduled(Clock.ms());
    final (key, args) = sched && m.end != 0 ? ('Turns off {1} and back on {2}. Bells and drills carry on until then.', [whenText(m.start), whenText(m.end)])
        : sched ? ('Turns off {1}, until you turn it back on. Bells and drills carry on until then.', [whenText(m.start)])
        : m.end != 0 ? ('Back on automatically {1}. No bells or drill reminders until then.', [whenText(m.end)])
        : ('Off until you turn it back on. No bells or drill reminders until then.', <String>[]);
    final quiet = greeting(m.reason).replaceAll('🙏', '').trim();
    return Container(padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(34), color: c.dark ? c.surfaceHigh.withValues(alpha: .55) : Color.alphaBlend(c.primary.withValues(alpha: .12), c.canvas),
            boxShadow: c.dark ? null : [BoxShadow(color: c.primary.withValues(alpha: .18), blurRadius: 22, offset: const Offset(0, 8))]),
        child: Container(padding: const EdgeInsets.fromLTRB(20, 22, 20, 20), decoration: BoxDecoration(borderRadius: BorderRadius.circular(28), color: c.surface, border: Border.all(color: c.primary, width: c.dark ? 1.5 : 4)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(width: 52, height: 52, padding: const EdgeInsets.all(4), decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: c.outline.withValues(alpha: .45))),
                    child: IconDisc(Icons.power_settings_new, c.primaryContainer, c.primary, icons: 24)),
                gapW(16),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  T(lt('MASTER OFF'), Ty.eyebrow, c.primary, raw: true), T(lt(sched ? 'Master Off is scheduled' : 'Smriti is off'), Ty.head(22, 28), c.ink, raw: true)])),
              ]),
              gapH(16), _boldFill(I18n.template(key), args, Ty.body, c.ink),
              if (m.reason.isNotEmpty) ...[gapH(6), T('$quiet${I18n.hindi ? '।' : '.'}', Ty.body, c.inkMuted, raw: true)],
              gapH(18),
              Row(children: [
                Expanded(child: sched ? SButton(lt('Change'), onChange, icon: Icons.edit_calendar_outlined, large: true, fill: true)
                    : SButton(lt('Turn on now'), s.turnOn, icon: Icons.power_settings_new, large: true, fill: true)),
                gapW(10),
                SButton(lt(sched ? 'Cancel' : 'Change'), sched ? s.cancelScheduled : onChange, kind: Btn.outlined, large: true),
              ]),
            ])));
  }
}

/// Set up or change Master Off: off now or later, back on a date or when the user turns it on, and a reason.
void showMasterOffSheet(BuildContext context) => sheet(context, (_) => const _MasterOffSheet());

class _MasterOffSheet extends StatefulWidget {
  const _MasterOffSheet();
  @override
  State<_MasterOffSheet> createState() => _MasterOffSheetState();
}

class _MasterOffSheetState extends State<_MasterOffSheet> {
  final _now = Clock.ms();
  late final MasterOff? m = context.readStore.s.masterOff;
  late final bool _already = m?.isOff(_now) ?? false;
  late bool _later = m != null && !_already, _until = m == null || m!.end != 0;
  late int _start = m != null && !_already ? m!.start : 0, _end = m?.end ?? 0;
  late String _reason = m?.reason ?? '';
  String? _error;

  int get _from => _later && _start > 0 ? _start : _already ? m!.start : _now;

  Future<void> _pick(bool end) async {
    final minDay = dayOf(fromMs(end && _from > _now ? _from : _now)), cur = end ? _end : _start;
    final init = cur > 0 && !dayOf(fromMs(cur)).isBefore(minDay) ? dayOf(fromMs(cur)) : minDay;
    DateTime local(DateTime d) => DateTime(d.year, d.month, d.day);
    final d = await showDatePicker(context: context, initialDate: local(init), firstDate: local(minDay), lastDate: DateTime(minDay.year + 2, 12, 31), helpText: '', cancelText: tr('Cancel'), confirmText: lt('Next'));
    if (d == null || !mounted) return;
    final min = await pickTime(context, cur > 0 ? minuteOf(fromMs(cur)) : end ? 1290 : 360);
    if (min == null || !mounted) return;
    final ms = at(dayOf(d), min).millisecondsSinceEpoch, now = Clock.ms();
    setState(() {
      _error = null;
      if (!end) {
        if (ms <= now + 60000) {
          _error = lt('Pick a time later than now.');
        } else {
          _start = ms;
          _later = true;
          if (_end != 0 && _end <= ms) _end = 0;
        }
      } else {
        final from = _later && _start > 0 ? _start : now;
        if (ms <= (from > now ? from : now) + 60000) {
          _error = lt(_later ? 'Pick a time after Smriti turns off.' : 'Pick a time later than now.');
        } else {
          _end = ms;
          _until = true;
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, s = context.readStore;
    Widget chips(List<Widget> l) => Wrap(spacing: 8, runSpacing: 8, children: l);
    Widget raw(String t, TextStyle st, Color col) => T(t, st, col, raw: true);
    final can = (!_later || _start > Clock.ms()) && (!_until || _end > _from), from = _later || _already ? whenText(_from) : null;
    final summary = _later && _start == 0 ? lt('Choose date and time')
        : _until && _end <= _from ? lt('Choose when Smriti should turn back on.')
        : _until && from == null ? lt('Off from now until {1}, then Smriti turns itself back on.', whenText(_end))
        : _until ? lt('Off from {1} until {2}, then Smriti turns itself back on.', from, whenText(_end))
        : from == null ? lt('Off from now until you turn it back on.') : lt('Off from {1} until you turn it back on.', from);
    void close() => Navigator.pop(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      raw(lt('Master Off'), Ty.titleLg, c.ink), raw(lt('Pause all Smriti Bells and drill reminders'), Ty.body, c.inkMuted),
      if (_already) ...[gapH(12), raw(lt('Off since {1}', whenText(m!.start)), Ty.labelBold, c.primary)]
      else ...[
        SectionLabel(lt('Turn off')),
        chips([SelectChip(lt('Right now'), !_later, () => setState(() { _later = false; _error = null; })),
          SelectChip(lt('Later, on a date'), _later, () { setState(() => _later = true); if (_start == 0) _pick(false); })]),
        if (_later) ...[gapH(10), PickerField(_start > 0 ? whenText(_start) : lt('Choose date and time'), () => _pick(false), icon: Icons.calendar_month_outlined)],
      ],
      SectionLabel(lt('Turn back on')),
      chips([SelectChip(lt('On a date'), _until, () { setState(() => _until = true); if (_end == 0) _pick(true); }),
        SelectChip(lt('When I turn it on'), !_until, () => setState(() { _until = false; _error = null; }))]),
      if (_until) ...[gapH(10), PickerField(_end > 0 ? whenText(_end) : lt('Choose date and time'), () => _pick(true), icon: Icons.calendar_month_outlined)]
      else ...[gapH(6), raw(lt("Smriti will check in now and then, so it isn't forgotten."), Ty.label, c.inkMuted)],
      if (_error != null) ...[gapH(8), raw(_error!, Ty.labelBold, c.clay)],
      SectionLabel(lt('Reason (optional)')),
      chips([for (final r in MasterOff.reasons) SelectChip(reasonLabel(r), _reason == r, () => setState(() => _reason = _reason == r ? '' : r))]),
      gapH(18),
      Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: c.surfaceSunk, borderRadius: BorderRadius.circular(16)), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.info_outline, size: 18, color: c.primary), gapW(8), Expanded(child: raw(summary, ts(14, 20), c.ink))])),
      gapH(14),
      SButton(lt(m != null ? 'Save changes' : _later ? 'Schedule Master Off' : 'Turn off Smriti'), () { s.saveMasterOff(_later ? _start : null, _until ? _end : 0, _reason); close(); },
          icon: Icons.power_settings_new, large: true, enabled: can),
      if (m != null) ...[gapH(4), SButton(lt(_already ? 'Turn Smriti on now' : 'Cancel Master Off'), () { _already ? s.turnOn() : s.cancelScheduled(); close(); }, kind: Btn.text)],
    ]);
  }
}
