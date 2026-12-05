import 'package:material_ui/material_ui.dart';

/// Running text, justified (straight left and right edges) when its lines are long enough.
///
/// Use it instead of [Text] for sentences and paragraphs. Justifying spreads the spaces of every line but the
/// last, so a short line (a narrow phone, large text, a small card) would get wide gaps between words; there the
/// text stays left-aligned instead. Text that fits on one line looks the same either way.
///
/// It measures its own width after it is drawn, not with a LayoutBuilder, so it also works inside dialogs and
/// rows that size themselves to their content. Justifying never moves a line break, so nothing jumps.
class Paragraph extends StatefulWidget {
  const Paragraph(this.data, {super.key, this.style, this.overflow, this.softWrap, this.semanticsLabel});

  final String data;
  final TextStyle? style;
  final TextOverflow? overflow;
  final bool? softWrap;
  final String? semanticsLabel;

  /// Below about this many letters per line, justified text shows gaps between words.
  static const minLettersPerLine = 40;

  /// Whether text in [style] is justified when its lines are [width] wide.
  static bool justifies(BuildContext context, double width, TextStyle? style) {
    if (!width.isFinite) return false;
    final fontSize = DefaultTextStyle.of(context).style.merge(style).fontSize ?? 14;
    // A letter is about half as wide as the font size, on average, with the spaces.
    final letter = MediaQuery.textScalerOf(context).scale(fontSize) * .5;
    return width / letter >= minLettersPerLine;
  }

  @override
  State<Paragraph> createState() => _ParagraphState();
}

class _ParagraphState extends State<Paragraph> {
  bool _justify = false;

  @override
  Widget build(BuildContext context) {
    // Checked again when the window or the text size changes.
    MediaQuery.sizeOf(context);
    MediaQuery.textScalerOf(context);
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    return Text(
      widget.data,
      style: widget.style,
      overflow: widget.overflow,
      softWrap: widget.softWrap,
      semanticsLabel: widget.semanticsLabel,
      textAlign: _justify ? TextAlign.justify : TextAlign.start,
    );
  }

  void _measure() {
    if (!mounted) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final justify = Paragraph.justifies(context, box.size.width, widget.style);
    if (justify != _justify) setState(() => _justify = justify);
  }
}
