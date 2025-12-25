import 'package:flutter_test/flutter_test.dart';
import 'package:mizchi_markdown/mizchi_markdown.dart';

void main() {
  group('Block parser tests', () {
    test('parse heading', () {
      final result = parse('# Hello World\n');
      final blocks = result.document.children;
      expect(blocks.length, 1);

      final block = blocks[0];
      if (block is Heading) {
        expect(block.level, 1);
        expect(block.style, HeadingStyle.atx);
        expect(block.children.length, 1);
        final child = block.children[0];
        if (child is Text) {
          expect(child.content, 'Hello World');
        } else {
          fail('Expected text');
        }
      } else {
        fail('Expected heading');
      }
    });

    test('parse heading level 2-6', () {
      for (var level = 2; level <= 6; level++) {
        final prefix = '#' * level;
        final result = parse('$prefix Test\n');
        final block = result.document.children[0];
        if (block is Heading) {
          expect(block.level, level);
        } else {
          fail('Expected heading');
        }
      }
    });

    test('parse heading with closing hashes', () {
      final result = parse('## Title ##\n');
      final block = result.document.children[0];
      if (block is Heading) {
        expect(block.level, 2);
        expect(block.closingHashes, 2);
      } else {
        fail('Expected heading');
      }
    });

    test('parse paragraph', () {
      final result = parse('Hello world.\n');
      final block = result.document.children[0];
      if (block is Paragraph) {
        final child = block.children[0];
        if (child is Text) {
          expect(child.content, 'Hello world.');
        } else {
          fail('Expected text');
        }
      } else {
        fail('Expected paragraph');
      }
    });

    test('parse multiline paragraph', () {
      final result = parse('Line 1\nLine 2\n');
      final block = result.document.children[0];
      if (block is Paragraph) {
        expect(block.children.length >= 2, true);
        final child = block.children[0];
        if (child is Text) {
          expect(child.content, 'Line 1');
        } else {
          fail('Expected text');
        }
      } else {
        fail('Expected paragraph');
      }
    });

    test('parse fenced code block', () {
      final result = parse("```js\nconsole.log('hello');\n```\n");
      final block = result.document.children[0];
      if (block is FencedCode) {
        expect(block.info, 'js');
        expect(block.code, "console.log('hello');\n");
        expect(block.fenceMarker, FenceMarker.backtick);
        expect(block.fenceLength, 3);
      } else {
        fail('Expected fenced code');
      }
    });

    test('parse fenced code with tilde', () {
      final result = parse("~~~python\nprint('hello')\n~~~\n");
      final block = result.document.children[0];
      if (block is FencedCode) {
        expect(block.info, 'python');
        expect(block.fenceMarker, FenceMarker.tilde);
      } else {
        fail('Expected fenced code');
      }
    });

    test('parse fenced code with filename', () {
      final result = parse("```json:package.json\n{\"name\": \"test\"}\n```\n");
      final block = result.document.children[0];
      if (block is FencedCode) {
        expect(block.info, 'json:package.json');
      } else {
        fail('Expected fenced code');
      }
    });

    test('parse thematic break', () {
      final result = parse('text\n\n---\n');
      var found = false;
      for (var block in result.document.children) {
        if (block is ThematicBreak) {
          expect(block.marker, '-');
          expect(block.count, 3);
          found = true;
        }
      }
      expect(found, true);
    });

    test('parse thematic break with asterisk', () {
      final result = parse('***\n');
      final block = result.document.children[0];
      if (block is ThematicBreak) {
        expect(block.marker, '*');
      } else {
        fail('Expected thematic break');
      }
    });

    test('parse blockquote', () {
      final result = parse('> Quote\n');
      final block = result.document.children[0];
      if (block is Blockquote) {
        expect(block.children.length, 1);
        final p = block.children[0];
        if (p is Paragraph) {
          final t = p.children[0];
          if (t is Text) {
            expect(t.content, 'Quote');
          } else {
            fail('Expected text');
          }
        } else {
          fail('Expected paragraph in blockquote');
        }
      } else {
        fail('Expected blockquote');
      }
    });

    test('parse bullet list', () {
      final result = parse('- Item 1\n- Item 2\n');
      final block = result.document.children[0];
      if (block is BulletList) {
        expect(block.marker, BulletMarker.dash);
        expect(block.items.length, 2);
        expect(block.tight, true);
      } else {
        fail('Expected bullet list');
      }
    });

    test('parse ordered list', () {
      final result = parse('1. First\n2. Second\n');
      final block = result.document.children[0];
      if (block is OrderedList) {
        expect(block.start, 1);
        expect(block.delimiter, OrderedDelimiter.dot);
        expect(block.items.length, 2);
      } else {
        fail('Expected ordered list');
      }
    });

    test('parse indented code', () {
      final result = parse('    code line\n    more code\n');
      final block = result.document.children[0];
      if (block is IndentedCode) {
        expect(block.code, 'code line\nmore code');
      } else {
        fail('Expected indented code');
      }
    });

    // Bạn có thể tiếp tục chuyển các test khác theo cùng mẫu: Heading Setext, Frontmatter, LinkDefinition, MixedContent, Table, TaskList...
  });
}
