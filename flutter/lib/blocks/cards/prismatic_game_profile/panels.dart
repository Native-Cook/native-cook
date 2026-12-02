// The switch and text field are the Cupertino widgets (Swift uses UISwitch and UITextField).
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';

import '../../../shared/paint_kit.dart';
import 'scene.dart';

enum PrismaticPanelKind { settings, friend, game, home, store }

/// PrismaticGameProfilePanel.swift: honest local actions; profile numbers and currency never change.
class PrismaticPanel extends StatefulWidget {
  const PrismaticPanel({
    super.key,
    required this.kind,
    required this.reduced,
    required this.friends,
    required this.saved,
    required this.onClose,
    required this.onReduced,
    required this.onAddFriend,
    required this.onSave,
    required this.onPreview,
  });

  final PrismaticPanelKind kind;
  final bool reduced, saved;
  final List<String> friends;
  final VoidCallback onClose;
  final ValueChanged<bool> onReduced;
  final ValueChanged<String> onAddFriend;
  final bool Function() onSave;
  final ValueChanged<int> onPreview;

  @override
  State<PrismaticPanel> createState() => _PrismaticPanelState();
}

class _PrismaticPanelState extends State<PrismaticPanel> {
  final _username = TextEditingController();
  late final List<String> _names = [...widget.friends];
  late bool _saved = widget.saved;
  late bool _reduced = widget.reduced;

  @override
  void dispose() {
    _username.dispose();
    super.dispose();
  }

  Widget _text(String content, double size) => Text(
    content,
    style: TextStyle(
      fontFamily: systemFamily(size),
      fontSize: size,
      color: rgb(0x536B7D),
    ),
  );

  Widget _button(String title, VoidCallback action, {String? label}) =>
      Semantics(
        button: true,
        label: label ?? title,
        excludeSemantics: true,
        child: GestureDetector(
          onTap: action,
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: rgb(0x006BC8),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              title,
              style: const TextStyle(
                fontFamily: 'CupertinoSystemText',
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: Color(0xFFFFFFFF),
              ),
            ),
          ),
        ),
      );

  List<Widget> _content() {
    switch (widget.kind) {
      case PrismaticPanelKind.settings:
        return [
          Row(
            children: [
              Expanded(child: _text('Reduce motion', 16)),
              Semantics(
                label: 'Reduce motion for this profile',
                child: CupertinoSwitch(
                  value: _reduced,
                  onChanged: (value) {
                    setState(() => _reduced = value);
                    widget.onReduced(value);
                  },
                ),
              ),
            ],
          ),
          _text(
            'This local preference also respects your system’s Reduce Motion setting.',
            13,
          ),
        ];
      case PrismaticPanelKind.friend:
        return [
          Semantics(
            label: "Local friend's username",
            child: CupertinoTextField(
              controller: _username,
              placeholder: 'Username',
              autocorrect: false,
              textCapitalization: TextCapitalization.none,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
            ),
          ),
          _button('Add locally', () {
            final value = _username.text.trim();
            if (value.isEmpty) return;
            widget.onAddFriend(value);
            setState(() {
              if (!_names.contains(value)) _names.add(value);
              _username.clear();
            });
            FocusScope.of(context).unfocus();
          }),
          if (_names.isNotEmpty)
            Text(
              _names.map((n) => '$n · Saved locally').join('\n'),
              style: TextStyle(
                fontFamily: 'CupertinoSystemText',
                fontSize: 17,
                color: rgb(0x000000),
              ),
            ),
          _text('No friend request is sent from this demo.', 13),
        ];
      case PrismaticPanelKind.game:
        final image = PrismaticResources.images['game'];
        return [
          SizedBox(
            height: 160,
            child: image == null
                ? null
                : RawImage(image: image, fit: BoxFit.contain),
          ),
          _text('87% likes · 315.6K plays', 16),
          _text('Local game preview. No external game is launched.', 13),
          _button(
            _saved ? 'Saved locally' : 'Save locally',
            () => setState(() => _saved = widget.onSave()),
          ),
        ];
      case PrismaticPanelKind.store:
        return [
          _text('Preview an object without spending rubies or coins.', 13),
          for (final (index, name) in const [
            (0, 'Crown'),
            (1, 'Shield'),
            (2, 'Diamond'),
          ])
            _button(
              '$name · Preview',
              () => widget.onPreview(index),
              label: 'Preview $name badge without a purchase',
            ),
        ];
      case PrismaticPanelKind.home:
        return [
          _text('Everen’s local profile', 16),
          _text('Skills 1.500 · Ruby balance 72,498 · Coin balance 15,380', 13),
          _button('View profile', widget.onClose),
          _text(
            'All previews stay on this device. No purchases or external game launch occur.',
            13,
          ),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    final heading = switch (widget.kind) {
      PrismaticPanelKind.settings => 'Profile settings',
      PrismaticPanelKind.friend => 'Local friends',
      PrismaticPanelKind.game => 'Neon Run',
      PrismaticPanelKind.home => 'Home preview',
      PrismaticPanelKind.store => 'Badge previews',
    };
    final children = _content();
    return Stack(
      children: [
        Positioned.fill(
          child: Semantics(
            button: true,
            label: 'Close profile panel',
            child: GestureDetector(
              onTap: widget.onClose,
              child: ColoredBox(color: rgb(0x102E4D, .13)),
            ),
          ),
        ),
        Positioned(
          left: 20,
          top: 220,
          width: 353,
          height: 440,
          child: Semantics(
            scopesRoute: true,
            explicitChildNodes: true,
            child: Container(
              decoration: BoxDecoration(
                color: rgb(0xF4FBFF),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: rgb(0xCFDFEC)),
              ),
              child: Stack(
                children: [
                  Positioned(
                    left: 18,
                    top: 14,
                    width: 285,
                    height: 30,
                    child: Semantics(
                      header: true,
                      child: Text(
                        heading,
                        style: TextStyle(
                          fontFamily: 'CupertinoSystemDisplay',
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: rgb(0x102E45),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 305,
                    top: 2,
                    width: 44,
                    height: 48,
                    child: Semantics(
                      button: true,
                      label: 'Close profile panel',
                      excludeSemantics: true,
                      child: GestureDetector(
                        onTap: widget.onClose,
                        behavior: HitTestBehavior.opaque,
                        child: Center(
                          child: Text(
                            pgGlyph('close'),
                            style: TextStyle(
                              fontFamily: pgIconFamily,
                              fontSize: 22,
                              height: 1,
                              color: rgb(0x1A4B71),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    top: 56,
                    width: 353,
                    height: 370,
                    child: SingleChildScrollView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < children.length; i++) ...[
                            if (i > 0) const SizedBox(height: 14),
                            children[i],
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
