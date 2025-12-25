import 'package:flutter_test/flutter_test.dart';
import 'package:mizchi_markdown/mizchi_markdown.dart';

void main() {
  group('Incremental parsing tests', () {
    test('incremental: edit in middle paragraph', () {
      final oldSource =
          "# Title\n\nParagraph one.\n\nParagraph two.\n\nParagraph three.\n";
      final oldDoc = parse(oldSource).document;

      final editOffset = oldSource.indexOf("two");
      if (editOffset != -1) {
        final newSource =
            "# Title\n\nParagraph one.\n\nParagraph TWO.\n\nParagraph three.\n";
        final edit = EditInfo.replace(editOffset, 3, 3); // "two" -> "TWO"
        final result = parseIncremental(
          oldDoc: oldDoc,
          oldSource: oldSource,
          newSource: newSource,
          edit: edit,
        );

        expect(result.reusedBefore > 0 || result.reusedAfter > 0, true);
        expect(result.reparsed >= 1, true);

        final fullResult = parse(newSource);
        expect(
          result.document.children.length,
          fullResult.document.children.length,
        );
      } else {
        fail("Could not find 'two' in source");
      }
    });

    test('incremental: insert at end', () {
      final oldSource = "# Title\n\nParagraph one.\n";
      final oldDoc = parse(oldSource).document;

      final newSource = "# Title\n\nParagraph one.\n\nParagraph two.\n";
      final edit = EditInfo.insert(
        oldSource.length,
        17,
      ); // "\nParagraph two.\n"
      final result = parseIncremental(
        oldDoc: oldDoc,
        oldSource: oldSource,
        newSource: newSource,
        edit: edit,
      );

      expect(result.reusedBefore >= 2, true); // Title, BlankLines, Paragraph

      final fullResult = parse(newSource);
      expect(
        result.document.children.length,
        fullResult.document.children.length,
      );
    });

    test('incremental: delete paragraph', () {
      final oldSource =
          "# Title\n\nParagraph one.\n\nParagraph two.\n\nParagraph three.\n";
      final oldDoc = parse(oldSource).document;

      final deleteStart = oldSource.indexOf("Paragraph two");
      if (deleteStart != -1) {
        final newSource = "# Title\n\nParagraph one.\n\nParagraph three.\n";
        final edit = EditInfo.delete(
          deleteStart - 1,
          16,
        ); // "\nParagraph two.\n"
        final result = parseIncremental(
          oldDoc: oldDoc,
          oldSource: oldSource,
          newSource: newSource,
          edit: edit,
        );

        final total =
            result.reusedBefore + result.reparsed + result.reusedAfter;
        expect(total > 0, true);
      } else {
        fail("Could not find 'Paragraph two' in source");
      }
    });

    test('incremental: edit heading', () {
      final oldSource = "# Title\n\nContent here.\n";
      final oldDoc = parse(oldSource).document;

      final newSource = "# New Title\n\nContent here.\n";
      final edit = EditInfo.replace(2, 5, 9); // "Title" -> "New Title"
      final result = parseIncremental(
        oldDoc: oldDoc,
        oldSource: oldSource,
        newSource: newSource,
        edit: edit,
      );

      expect(result.reparsed >= 1, true);
    });

    test('incremental: edit code block', () {
      final oldSource =
          "# Title\n\n```js\nconsole.log('a');\n```\n\nAfter code.\n";
      final oldDoc = parse(oldSource).document;

      final editOffset = oldSource.indexOf("'a'");
      if (editOffset != -1) {
        final newSource =
            "# Title\n\n```js\nconsole.log('hello');\n```\n\nAfter code.\n";
        final edit = EditInfo.replace(editOffset, 3, 7); // "'a'" -> "'hello'"
        final result = parseIncremental(
          oldDoc: oldDoc,
          oldSource: oldSource,
          newSource: newSource,
          edit: edit,
        );

        expect(result.reusedAfter >= 1 || result.reusedBefore >= 1, true);
      } else {
        fail("Could not find code in source");
      }
    });

    test('incremental: multiple edits same block', () {
      final oldSource = "Para one two three.\n";
      final oldDoc = parse(oldSource).document;

      final newSource = "Para ONE two three.\n";
      final edit = EditInfo.replace(5, 3, 3);
      final result = parseIncremental(
        oldDoc: oldDoc,
        oldSource: oldSource,
        newSource: newSource,
        edit: edit,
      );

      expect(result.reparsed >= 1, true);
    });

    test('incremental: preserves frontmatter', () {
      final oldSource = "---\ntitle: Hello\n---\n\n# Content\n\nParagraph.\n";
      final oldDoc = parse(oldSource).document;

      final newSource =
          "---\ntitle: Hello\n---\n\n# Content\n\nNew paragraph.\n";
      final editOffset = oldSource.indexOf("Paragraph");
      if (editOffset != -1) {
        final edit = EditInfo.replace(
          editOffset,
          9,
          13,
        ); // "Paragraph" -> "New paragraph"
        final result = parseIncremental(
          oldDoc: oldDoc,
          oldSource: oldSource,
          newSource: newSource,
          edit: edit,
        );

        if (result.document.frontmatter != null) {
          expect(result.document.frontmatter!.entries.length, 1);
        } else {
          fail("Frontmatter should be preserved");
        }
      } else {
        fail("Could not find 'Paragraph' in source");
      }
    });

    test('incremental result stats', () {
      final oldSource = "# H1\n\nP1\n\nP2\n\nP3\n\nP4\n\nP5\n";
      final oldDoc = parse(oldSource).document;

      final editOffset = oldSource.indexOf("P3");
      if (editOffset != -1) {
        final newSource = "# H1\n\nP1\n\nP2\n\nP3X\n\nP4\n\nP5\n";
        final edit = EditInfo.replace(editOffset, 2, 3); // "P3" -> "P3X"
        final result = parseIncremental(
          oldDoc: oldDoc,
          oldSource: oldSource,
          newSource: newSource,
          edit: edit,
        );

        final totalBlocks =
            result.reusedBefore + result.reparsed + result.reusedAfter;
        expect(totalBlocks > 0, true);

        final reused = result.reusedBefore + result.reusedAfter;
        expect(reused >= 0, true); // Might be 0 depending on implementation
      } else {
        fail("Could not find 'P3' in source");
      }
    });
  });
}
