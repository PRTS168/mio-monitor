/*
Copyright (c) 2024 Matej Knopp, Superlist and the contributors

MIT LICENSE

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies
of the Software, and to permit persons to whom the Software is furnished to do
so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS
FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS
OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY,
WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR
IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
*/

import 'package:flutter/rendering.dart';

class OffsetToRevealContext {
  OffsetToRevealContext({required this.viewport, required this.alignment});

  final RenderAbstractViewport viewport;
  final double alignment;

  void registerOffsetResolvedCallback(ValueSetter<RevealedOffset> callback) {
    _offsetResolvedCallbacks.add(callback);
  }

  final _offsetResolvedCallbacks = <ValueSetter<RevealedOffset>>[];

  static final _contexts = <OffsetToRevealContext>[];

  static OffsetToRevealContext? current() {
    if (_contexts.isEmpty) return null;
    return _contexts.last;
  }
}

extension RenderViewportExt on RenderAbstractViewport {
  RevealedOffset getOffsetToRevealExt(RenderObject target, double alignment) {
    final context = OffsetToRevealContext(viewport: this, alignment: alignment);
    OffsetToRevealContext._contexts.add(context);
    final result = getOffsetToReveal(target, alignment);
    OffsetToRevealContext._contexts.removeLast();
    for (final callback in context._offsetResolvedCallbacks) {
      callback(result);
    }
    return result;
  }
}
