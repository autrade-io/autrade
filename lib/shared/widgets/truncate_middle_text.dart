import 'package:flutter/material.dart';

class TruncatedMiddleText extends StatelessWidget {
  final String string;
  final TextStyle style;
  final int level;

  const TruncatedMiddleText(
    this.string, {
    this.style = const TextStyle(),
    this.level = 6,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    // The two parts are laid out left to right in every language, so that
    // in Hebrew or Arabic the end of an address is not drawn before its
    // start. In a right-to-left page the value still sits at the right.
    final outerRtl = Directionality.maybeOf(context) == TextDirection.rtl;
    if (string.length < level) {
      return Text(string, style: style, textDirection: TextDirection.ltr);
    }
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        mainAxisSize: MainAxisSize.max,
        mainAxisAlignment: outerRtl
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        children: <Widget>[
          Flexible(
            child: Text(
              string.substring(0, string.length - level + 1),
              key: key,
              overflow: TextOverflow.ellipsis,
              style: style.copyWith(fontFamily: 'Sans-Serif, Arial'),
              textAlign: TextAlign.center,
            ),
          ),
          Text(
            string.substring(string.length - level + 1),
            style: style.copyWith(fontFamily: 'Sans-Serif, Arial'),
          ),
        ],
      ),
    );
  }
}
