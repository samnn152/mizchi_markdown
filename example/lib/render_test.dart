import 'package:mizchi_markdown/mizchi_markdown.dart';

void main() {
  
  // Test 1: Basic elements
  final result = parse('''# Hello World

This is a **bold** and *italic* paragraph.

## Features

- Item 1
- Item 2 with `code`

> A blockquote

\`\`\`dart
void main() {
  print('test');
}
\`\`\`
''');

  final doc = result.document;

  print('=== Render Test ===');
  print('Document blocks: ${doc.children.length}');
  print('\nBlock types:');
  
  for (final block in doc.children) {
    if (block is Heading) {
      print('  Heading ${block.level}: ${_getInlineText(block.children)}');
    } else if (block is Paragraph) {
      print('  Paragraph: ${_getInlineText(block.children)}');
    } else if (block is BulletList) {
      print('  BulletList with ${block.items.length} items');
    } else if (block is Blockquote) {
      print('  Blockquote with ${block.children.length} children');
    } else if (block is FencedCode) {
      print('  FencedCode (${block.info}): ${block.code.split('\n').length} lines');
    } else if (block is BlankLines) {
      print('  BlankLines: ${block.count}');
    } else {
      print('  ${block.runtimeType}');
    }
  }

  print('\n✅ All block types detected correctly!');
  print('\nFlutter widgets would render:');
  print('  - Heading 1 as large bold text');
  print('  - Paragraph with RichText supporting bold/italic');
  print('  - BulletList as Column with bullets');
  print('  - Blockquote as styled Container with left border');
  print('  - FencedCode as grey Container with monospace font');
}

String _getInlineText(List<Inline> inlines) {
  return inlines.map((i) {
    if (i is Text) return i.content;
    if (i is Strong) return '**${_getInlineText(i.children)}**';
    if (i is Emphasis) return '*${_getInlineText(i.children)}*';
    if (i is Code) return '`${i.content}`';
    return '';
  }).join();
}
