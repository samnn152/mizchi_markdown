import 'package:flutter_test/flutter_test.dart';
import 'package:mizchi_markdown/mizchi_markdown.dart';

void main() {
  group('Inline parser tests', () {
    test('parse inline text', () {
      final inlines = parseInlines('Hello World');
      expect(inlines.length, 1);
      final inline = inlines[0];
      if (inline is Text) {
        expect(inline.content, 'Hello World');
      } else {
        fail('Expected Text');
      }
    });

    test('parse emphasis with asterisk', () {
      final inlines = parseInlines('Hello *world*');
      expect(inlines.length, 2);
      final inline = inlines[1];
      if (inline is Emphasis) {
        expect(inline.marker, EmphasisMarker.asterisk);
        expect(inline.children.length, 1);
      } else {
        fail('Expected Emphasis');
      }
    });

    test('parse emphasis with underscore', () {
      final inlines = parseInlines('Hello _world_');
      expect(inlines.length, 2);
      final inline = inlines[1];
      if (inline is Emphasis) {
        expect(inline.marker, EmphasisMarker.underscore);
      } else {
        fail('Expected Emphasis');
      }
    });

    test('parse strong with asterisk', () {
      final inlines = parseInlines('Hello **world**');
      expect(inlines.length, 2);
      final inline = inlines[1];
      if (inline is Strong) {
        expect(inline.marker, EmphasisMarker.asterisk);
        expect(inline.children.length, 1);
      } else {
        fail('Expected Strong');
      }
    });

    test('parse strong with underscore', () {
      final inlines = parseInlines('Hello __world__');
      expect(inlines.length, 2);
      final inline = inlines[1];
      if (inline is Strong) {
        expect(inline.marker, EmphasisMarker.underscore);
      } else {
        fail('Expected Strong');
      }
    });

    test('parse inline code', () {
      final inlines = parseInlines('Hello `code` world');
      expect(inlines.length, 3);
      final inline = inlines[1];
      if (inline is Code) {
        expect(inline.content, 'code');
        expect(inline.backtickCount, 1);
      } else {
        fail('Expected Code');
      }
    });

    test('parse inline code with double backticks', () {
      final inlines = parseInlines('Use ``code with `backticks` inside``');
      final inline = inlines[1];
      if (inline is Code) {
        expect(inline.backtickCount, 2);
        expect(inline.content.contains('`'), true);
      } else {
        fail('Expected Code');
      }
    });

    test('parse link', () {
      final inlines = parseInlines('Click [here](https://example.com)');
      expect(inlines.length, 2);
      final inline = inlines[1];
      if (inline is Link) {
        expect(inline.url, 'https://example.com');
        expect(inline.title, '');
        expect(inline.children.length, 1);
      } else {
        fail('Expected Link');
      }
    });

    test('parse link with title', () {
      final inlines = parseInlines('[link](https://example.com "Title")');
      final inline = inlines[0];
      if (inline is Link) {
        expect(inline.url, 'https://example.com');
        expect(inline.title, 'Title');
      } else {
        fail('Expected Link');
      }
    });

    test('parse reference link', () {
      final inlines = parseInlines('[text][ref]');
      final inline = inlines[0];
      if (inline is RefLink) {
        expect(inline.label, 'ref');
        expect(inline.children.length, 1);
      } else {
        fail('Expected RefLink');
      }
    });

    test('parse image', () {
      final inlines = parseInlines('![alt text](image.png)');
      final inline = inlines[0];
      if (inline is Image) {
        expect(inline.alt, 'alt text');
        expect(inline.url, 'image.png');
        expect(inline.title, '');
      } else {
        fail('Expected Image');
      }
    });

    test('parse image with title', () {
      final inlines = parseInlines('![alt](image.png "Title")');
      final inline = inlines[0];
      if (inline is Image) {
        expect(inline.alt, 'alt');
        expect(inline.url, 'image.png');
        expect(inline.title, 'Title');
      } else {
        fail('Expected Image');
      }
    });

    test('parse reference image', () {
      final inlines = parseInlines('![alt][ref]');
      final inline = inlines[0];
      if (inline is RefImage) {
        expect(inline.alt, 'alt');
        expect(inline.label, 'ref');
      } else {
        fail('Expected RefImage');
      }
    });

    test('parse autolink URL', () {
      final inlines = parseInlines('<https://example.com>');
      final inline = inlines[0];
      if (inline is Autolink) {
        expect(inline.url, 'https://example.com');
        expect(inline.isEmail, false);
      } else {
        fail('Expected Autolink');
      }
    });

    test('parse autolink email', () {
      final inlines = parseInlines('<user@example.com>');
      final inline = inlines[0];
      if (inline is Autolink) {
        expect(inline.url, 'user@example.com');
        expect(inline.isEmail, true);
      } else {
        fail('Expected Autolink');
      }
    });

    test('parse strikethrough', () {
      final inlines = parseInlines('Hello ~~deleted~~ world');
      expect(inlines.length, 3);
      final inline = inlines[1];
      if (inline is Strikethrough) {
        expect(inline.children.length, 1);
      } else {
        fail('Expected Strikethrough');
      }
    });

    test('parse hard break two spaces', () {
      final inlines = parseInlines('Line 1  \nLine 2');
      final hasHardBreak = inlines.any((i) =>
          i is HardBreak && i.style == HardBreakStyle.twoSpaces);
      expect(hasHardBreak, true);
    });

    test('parse hard break backslash', () {
      final inlines = parseInlines('Line 1\\\nLine 2');
      final hasHardBreak = inlines.any((i) =>
          i is HardBreak && i.style == HardBreakStyle.backslash);
      expect(hasHardBreak, true);
    });

    test('parse soft break', () {
      final inlines = parseInlines('Line 1\nLine 2');
      final hasSoftBreak = inlines.any((i) => i is SoftBreak);
      expect(hasSoftBreak, true);
    });

    test('parse escaped character', () {
      final inlines = parseInlines('Hello \\*not emphasis\\*');
      final isAllText =
          inlines.every((i) => i is Text);
      expect(isAllText, true);
    });

    test('parse nested emphasis in link', () {
      final inlines = parseInlines('[**bold** link](url)');
      final inline = inlines[0];
      if (inline is Link) {
        final firstChild = inline.children[0];
        if (firstChild is Strong) {
          // ok
        } else {
          fail('Expected Strong inside Link');
        }
      } else {
        fail('Expected Link');
      }
    });

    test('parse mixed inline content', () {
      final inlines = parseInlines('Hello *world* and `code`');
      expect(inlines.length >= 4, true);
    });
  });
}
