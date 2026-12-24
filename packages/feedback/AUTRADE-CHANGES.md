# Changes made for AuTrade

This folder holds feedback 3.2.0 by Jonas Uekötter (https://github.com/ueman/feedback),
under the Apache License 2.0 (see LICENSE). AuTrade changed one file:

- `lib/src/feedback_widget.dart`: the drawing toolbar (close, Navigate/Draw,
  undo, clear, colours) is placed on the reading-start side of the
  screenshot. In left-to-right languages it is now left of the screenshot;
  in right-to-left languages it stays on the right, as before. The gap
  between toolbar and screenshot follows the same side.

Nothing else was changed. The example and test folders of the original
package are left out.
