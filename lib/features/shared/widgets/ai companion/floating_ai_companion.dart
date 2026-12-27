import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'auri_character.dart';
import 'auri_controller.dart';
import 'auri_peek.dart';

/// AURI melayang ala AssistiveTouch.
/// - Geser ke mana saja, saat dilepas menempel ke sisi terdekat.
/// - Saat sudah di tepi, dorong lagi ke luar layar untuk menyembunyikan.
/// - Ketuk (atau geser ke dalam) AURI yang mengintip untuk memunculkan lagi.
class FloatingAiCompanion extends StatefulWidget {
  const FloatingAiCompanion({
    super.key,
    required this.child,
    required this.onOpenChat,
    required this.controller,
    this.enabled = true,
    this.bottomGap = 90, // ruang untuk bottom nav bar
    this.autoHideAfter = const Duration(seconds: 5),
  });

  final Widget child;
  final AuriController controller;

  /// Dipanggil saat tombol diketuk. Tombol disembunyikan sampai Future selesai.
  final Future<void> Function() onOpenChat;
  final bool enabled;
  final double bottomGap;

  /// Tombol sembunyi sendiri setelah tidak disentuh selama ini.
  final Duration autoHideAfter;

  @override
  State<FloatingAiCompanion> createState() => _FloatingAiCompanionState();
}

class _FloatingAiCompanionState extends State<FloatingAiCompanion> {
  static const double _size = 72; // lebar AURI
  static const double _height = _size * 1.1;
  static const double _margin = 8;
  static const double _tabWidth = AuriPeek.width;

  bool _onRight = true;
  double _yFraction = 0.7; // posisi vertikal 0..1, aman saat layar diputar
  Offset? _drag; // posisi sementara selama digeser
  bool _hidden = false;
  bool _chatOpen = false;
  bool _idle = false;
  Timer? _idleTimer;
  Timer? _hideTimer;

  @override
  void initState() {
    super.initState();
    _wake();
  }

  @override
  void dispose() {
    _idleTimer?.cancel();
    _hideTimer?.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant FloatingAiCompanion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled == widget.enabled) return;

    if (widget.enabled) {
      _hidden = false;
      _wake();
    } else {
      _idleTimer?.cancel();
      _hideTimer?.cancel();
      _drag = null;
    }
  }

  /// Terang kembali, meredup setelah 3 detik, lalu sembunyi sendiri.
  void _wake() {
    _idleTimer?.cancel();
    _idle = false;
    _idleTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _idle = true);
    });
    _hideTimer?.cancel();
    _hideTimer = Timer(widget.autoHideAfter, () {
      if (!mounted || _drag != null) return;
      if (widget.controller.isBusy) {
        _wake(); // AURI sedang berpikir/bicara, coba lagi nanti
        return;
      }
      setState(() => _hidden = true);
    });
  }

  Future<void> _openChat() async {
    if (_chatOpen) return;
    _hideTimer?.cancel();
    setState(() => _chatOpen = true);
    try {
      await widget.onOpenChat();
    } finally {
      if (mounted) {
        setState(() {
          _chatOpen = false;
          _wake();
        });
      }
    }
  }

  void _show() {
    HapticFeedback.lightImpact();
    setState(() {
      _hidden = false;
      _wake();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,
        if (widget.enabled && !_chatOpen)
          Positioned.fill(child: LayoutBuilder(builder: _buildBubble)),
      ],
    );
  }

  Widget _buildBubble(BuildContext context, BoxConstraints box) {
    final media = MediaQuery.of(context);
    final minY = media.padding.top + _margin;
    var maxY =
        box.maxHeight -
        _height -
        _margin -
        media.viewInsets.bottom - // keyboard
        (media.viewInsets.bottom > 0
            ? 0
            : media.padding.bottom + widget.bottomGap);
    if (maxY < minY) maxY = minY;

    final dockedX = _onRight ? box.maxWidth - _size - _margin : _margin;
    final dockedY = minY + (maxY - minY) * _yFraction;
    final pos = _drag ?? Offset(dockedX, dockedY);

    double fractionOf(double y) => maxY == minY
        ? 0
        : ((y - minY) / (maxY - minY)).clamp(0.0, 1.0).toDouble();

    final double left = _hidden
        ? (_onRight ? box.maxWidth - _tabWidth : 0)
        : pos.dx;

    return Stack(
      children: [
        AnimatedPositioned(
          // tanpa animasi saat jari masih menggeser
          duration: _drag != null
              ? Duration.zero
              : const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
          left: left,
          top: pos.dy,
          child: _hidden
              ? _buildTab(context, pos.dy, fractionOf)
              : GestureDetector(
                  onTap: _openChat,
                  onPanStart: (_) => setState(() {
                    _wake();
                    widget.controller.setWalking(true);
                    _drag = Offset(dockedX, dockedY);
                  }),
                  onPanUpdate: (d) => setState(() {
                    final next = _drag! + d.delta;
                    _drag = Offset(
                      next.dx,
                      next.dy.clamp(minY, maxY).toDouble(),
                    );
                  }),
                  onPanEnd: (d) {
                    widget.controller.setWalking(false);
                    final end = _drag!;
                    final vx = d.velocity.pixelsPerSecond.dx;
                    final startedRight = _onRight;
                    // seberapa jauh didorong keluar dari sisi tempat ia menempel
                    final push = startedRight
                        ? end.dx - dockedX
                        : dockedX - end.dx;
                    final outward = startedRight ? vx : -vx;
                    final hide = push > 16 || (push > 4 && outward > 600);

                    setState(() {
                      if (hide) {
                        _hidden = true;
                        HapticFeedback.mediumImpact();
                      } else {
                        _onRight = vx.abs() > 600
                            ? vx > 0
                            : end.dx + _size / 2 > box.maxWidth / 2;
                      }
                      _yFraction = fractionOf(end.dy);
                      _drag = null;
                      _wake();
                    });
                  },
                  onPanCancel: () => setState(() {
                    widget.controller.setWalking(false);
                    _drag = null;
                    _wake();
                  }),
                  child: _buildButton(context),
                ),
        ),
      ],
    );
  }

  Widget _buildButton(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Buka asisten AI',
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 300),
        opacity: _idle ? 0.7 : 1,
        child: AuriCharacter(controller: widget.controller, size: _size),
      ),
    );
  }

  Widget _buildTab(
    BuildContext context,
    double top,
    double Function(double) fractionOf,
  ) {
    return Semantics(
      button: true,
      label: 'Tampilkan asisten AI',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _show,
        onHorizontalDragEnd: (d) {
          final vx = d.primaryVelocity ?? 0;
          if (_onRight ? vx < 0 : vx > 0) _show();
        },
        onVerticalDragUpdate: (d) =>
            setState(() => _yFraction = fractionOf(top + d.delta.dy)),
        child: AuriPeek(onRight: _onRight),
      ),
    );
  }
}
