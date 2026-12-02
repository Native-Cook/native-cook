import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/paint_kit.dart';

TextStyle _text(double size, Color color, [FontWeight? weight]) => TextStyle(
  fontFamily: systemFamily(size),
  fontSize: size,
  color: color,
  fontWeight: weight,
);

const _blue = Color(0xFF007AFF);

/// The Savings Summary alert, in the look of the iOS one.
class TsmSummaryAlert extends StatelessWidget {
  const TsmSummaryAlert({super.key, required this.onClose});
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0x33000000),
    child: Center(
      child: Semantics(
        scopesRoute: true,
        explicitChildNodes: true,
        namesRoute: true,
        label: 'Savings Summary',
        child: Container(
          width: 270,
          decoration: BoxDecoration(
            color: const Color(0xF2F2F2F2),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 19, 16, 19),
                child: Column(
                  children: [
                    Text(
                      'Savings Summary',
                      style: _text(17, rgb(0x000000), FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'School Fees\nTarget reached: ₦70,000\nDuration: 3 months\nTransfers: 5',
                      textAlign: TextAlign.center,
                      style: _text(13, rgb(0x000000)),
                    ),
                  ],
                ),
              ),
              Container(height: .5, color: const Color(0x4D3C3C43)),
              Semantics(
                button: true,
                label: 'Done',
                onTap: onClose,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onClose,
                  child: SizedBox(
                    height: 44,
                    width: double.infinity,
                    child: Center(
                      child: Text(
                        'Done',
                        style: _text(17, _blue, FontWeight.w600),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Set New Goal: a sheet with a goal name and a target amount, Create Goal, then Goal Ready. The goal
/// stays on this device only, as in the source.
class TsmGoalSheet extends StatefulWidget {
  const TsmGoalSheet({super.key, required this.onClose});
  final VoidCallback onClose;

  @override
  State<TsmGoalSheet> createState() => _TsmGoalSheetState();
}

class _TsmGoalSheetState extends State<TsmGoalSheet> {
  final _name = TextEditingController();
  final _amount = TextEditingController();
  final _nameFocus = FocusNode();
  final _amountFocus = FocusNode();
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _name.addListener(_changed);
    _amount.addListener(_changed);
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    _nameFocus.dispose();
    _amountFocus.dispose();
    super.dispose();
  }

  double? get _value {
    final v = double.tryParse(_amount.text.replaceAll(',', ''));
    return v != null && v.isFinite && v > 0 ? v : null;
  }

  bool get _valid => _name.text.trim().isNotEmpty && _value != null;

  String _format(double v) {
    final s = v == v.roundToDouble()
        ? v.toStringAsFixed(0)
        : v.toStringAsFixed(2).replaceAll(RegExp(r'0$'), '');
    final parts = s.split('.');
    final digits = parts.first.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
    return parts.length > 1 ? '$digits.${parts[1]}' : digits;
  }

  Widget _barButton(String label, VoidCallback? onTap, {bool bold = false}) =>
      Semantics(
        button: true,
        enabled: onTap != null,
        label: label,
        onTap: onTap,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Text(
              label,
              style: _text(
                17,
                onTap == null ? rgb(0x3C3C43, .3) : _blue,
                bold ? FontWeight.w600 : null,
              ),
            ),
          ),
        ),
      );

  Widget _field(
    String hint,
    TextEditingController c,
    FocusNode f, {
    TextInputType? type,
    VoidCallback? next,
  }) {
    return Semantics(
      label: hint,
      textField: true,
      child: Stack(
        children: [
          if (c.text.isEmpty) Text(hint, style: _text(17, rgb(0x3C3C43, .3))),
          EditableText(
            controller: c,
            focusNode: f,
            style: _text(17, rgb(0x000000)),
            cursorColor: _blue,
            backgroundCursorColor: rgb(0x8E8E93),
            keyboardType: type,
            textInputAction: next == null
                ? TextInputAction.done
                : TextInputAction.next,
            onSubmitted: (_) => next?.call(),
          ),
        ],
      ),
    );
  }

  Widget _section(String? header, List<Widget> rows, {String? footer}) =>
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (header != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 7),
                child: Text(
                  header.toUpperCase(),
                  style: _text(13, rgb(0x6D6D72)),
                ),
              ),
            if (rows.isNotEmpty)
              Container(
                decoration: BoxDecoration(
                  color: rgb(0xFFFFFF),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < rows.length; i++) ...[
                      if (i > 0)
                        Container(
                          margin: const EdgeInsets.only(left: 16),
                          height: .5,
                          color: rgb(0x3C3C43, .29),
                        ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 11,
                        ),
                        child: SizedBox(width: double.infinity, child: rows[i]),
                      ),
                    ],
                  ],
                ),
              ),
            if (footer != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
                child: Text(footer, style: _text(13, rgb(0x3C3C43, .6))),
              ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: _ready ? widget.onClose : null,
            child: const ColoredBox(color: Color(0x33000000)),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: height * .5,
          child: Semantics(
            scopesRoute: true,
            explicitChildNodes: true,
            namesRoute: true,
            label: _ready ? 'Goal Ready' : 'Set New Goal',
            child: Container(
              decoration: BoxDecoration(
                color: rgb(0xF2F2F7),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(12),
                ),
              ),
              child: Column(
                children: [
                  SizedBox(
                    height: 56,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Text(
                          _ready ? 'Goal Ready' : 'Set New Goal',
                          style: _text(17, rgb(0x000000), FontWeight.w600),
                        ),
                        Positioned(
                          left: 0,
                          child: _ready
                              ? const SizedBox()
                              : _barButton('Cancel', widget.onClose),
                        ),
                        Positioned(
                          right: 0,
                          child: _ready
                              ? _barButton('Done', widget.onClose, bold: true)
                              : _barButton(
                                  'Create Goal',
                                  _valid ? _create : null,
                                  bold: true,
                                ),
                        ),
                      ],
                    ),
                  ),
                  if (_ready)
                    _section('Goal Ready', [
                      Text(_name.text.trim(), style: _text(17, rgb(0x000000))),
                      Text(
                        'Target: ₦${_format(_value ?? 0)}',
                        style: _text(17, rgb(0x000000)),
                      ),
                      Text(
                        'Your new goal is ready on this device.',
                        style: _text(17, rgb(0x3C3C43, .6)),
                      ),
                    ])
                  else ...[
                    _section('New savings goal', [
                      _field(
                        'Goal name',
                        _name,
                        _nameFocus,
                        next: _amountFocus.requestFocus,
                      ),
                      _field(
                        'Target amount',
                        _amount,
                        _amountFocus,
                        type: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                      ),
                    ]),
                    _section(
                      null,
                      const [],
                      footer:
                          'This creates a local goal. Your completed School Fees milestone stays unchanged.',
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _create() {
    _nameFocus.unfocus();
    _amountFocus.unfocus();
    setState(() => _ready = true);
  }
}
