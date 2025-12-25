# Markdown Renderer - Flutter UI Implementation

## Overview

The `MarkdownRenderer` widget is a complete Flutter implementation for rendering parsed markdown documents with beautiful formatting and styling.

## Features

✅ **Full Markdown Support:**
- Headings (h1-h6)
- Paragraphs with text wrapping
- Emphasis (italic) and Strong (bold) formatting
- Triple markers (***bold + italic***)
- Unclosed markers (lenient parsing)
- Inline code with background
- Links and strikethrough
- Bullet and ordered lists
- Blockquotes with left border
- Code blocks with language info
- Thematic breaks (horizontal rules)
- Blank lines and spacing

✅ **Live Editing:**
- Real-time preview as you type
- Split editor/preview layout
- Mobile-friendly responsive design
- Customizable styling

## Architecture

### Files

- **`lib/renderer.dart`** - Main `MarkdownRenderer` widget
- **`lib/parser.dart`** - Markdown parser (existing)
- **`lib/types.dart`** - AST type definitions (existing)
- **`example/lib/main.dart`** - Live editor example

### Widget Tree

```
MarkdownRenderer
├── SingleChildScrollView
    └── Column (for each block)
        ├── Heading (as Text)
        ├── Paragraph (as RichText)
        ├── FencedCode (as Container with code)
        ├── BulletList / OrderedList
        │   └── ListItem (with bullet/number)
        ├── Blockquote (with border)
        └── ThematicBreak (as Divider)
```

## Usage

### Basic Usage

```dart
import 'package:flutter/material.dart';
import 'package:mizchi_markdown/parser.dart';
import 'package:mizchi_markdown/renderer.dart';

void main() {
  runApp(MyApp());
}

class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final markdown = '# Hello\n\nThis is **bold** text.';
    final parser = Parser();
    final document = parser.parse(markdown);

    return MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: Text('Markdown')),
        body: MarkdownRenderer(document: document),
      ),
    );
  }
}
```

### With Live Editing

```dart
class MarkdownEditor extends StatefulWidget {
  @override
  State<MarkdownEditor> createState() => _MarkdownEditorState();
}

class _MarkdownEditorState extends State<MarkdownEditor> {
  late TextEditingController _controller;
  late Parser _parser;

  @override
  void initState() {
    super.initState();
    _parser = Parser();
    _controller = TextEditingController();
    _controller.addListener(() => setState(() {}));
  }

  @override
  Widget build(BuildContext context) {
    final document = _parser.parse(_controller.text);

    return Scaffold(
      body: Row(
        children: [
          // Editor
          Expanded(
            child: TextField(
              controller: _controller,
              maxLines: null,
              expands: true,
              decoration: InputDecoration(
                border: InputBorder.none,
                hintText: 'Enter markdown...',
              ),
            ),
          ),
          // Preview
          Expanded(
            child: MarkdownRenderer(document: document),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}
```

### Customization

```dart
MarkdownRenderer(
  document: document,
  // Customize base text style
  baseTextStyle: TextStyle(
    fontSize: 16,
    height: 1.6,
    color: Colors.black87,
  ),
  // Customize code block background
  codeBackgroundColor: Color(0xFFF5F5F5),
  // Add padding
  padding: EdgeInsets.all(24),
)
```

## Styling Examples

### Custom Theme

```dart
class ThemedMarkdownRenderer extends StatelessWidget {
  final Document document;

  const ThemedMarkdownRenderer({required this.document});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    return MarkdownRenderer(
      document: document,
      baseTextStyle: TextStyle(
        fontSize: 16,
        color: isDark ? Colors.white : Colors.black87,
        height: 1.6,
      ),
      codeBackgroundColor: isDark ? Color(0xFF1E1E1E) : Color(0xFFF5F5F5),
      padding: EdgeInsets.all(16),
    );
  }
}
```

### Custom List Rendering

To customize list rendering, create a wrapper widget:

```dart
class CustomMarkdownRenderer extends MarkdownRenderer {
  @override
  Widget _renderBulletList(BulletList list) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (int i = 0; i < list.items.length; i++)
            Padding(
              padding: EdgeInsets.only(left: 24, bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    margin: EdgeInsets.only(right: 12, top: 8),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.blue,
                    ),
                  ),
                  Expanded(
                    child: _renderListItemContent(list.items[i]),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
```

## Performance Characteristics

- **Parse Performance**: ~1-2ms for 2000+ char documents
- **Incremental Parsing**: 0ms reuse of unaffected blocks
- **Rendering**: Efficient use of RichText for inline formatting
- **Scroll Performance**: Smooth scrolling with SingleChildScrollView

## Supported Markdown Elements

| Element | Support | Example |
|---------|---------|---------|
| Heading | ✅ h1-h6 | `# Title` |
| Paragraph | ✅ | Multi-line text |
| Emphasis | ✅ | `*italic*` or `_italic_` |
| Strong | ✅ | `**bold**` or `__bold__` |
| Strikethrough | ✅ | `~~text~~` |
| Inline Code | ✅ | `` `code` `` |
| Code Block | ✅ | ` ```lang ... ``` ` |
| Links | ✅ | `[text](url)` |
| Lists | ✅ | `- item` or `1. item` |
| Blockquotes | ✅ | `> quote` |
| Horizontal Rule | ✅ | `---` or `***` |
| Line Break | ✅ | `\` at end of line |

## Integration with Incremental Parsing

For real-time editing with optimal performance, use incremental parsing:

```dart
import 'package:mizchi_markdown/incremental.dart';

class OptimizedMarkdownEditor extends StatefulWidget {
  @override
  State<OptimizedMarkdownEditor> createState() => _OptimizedMarkdownEditorState();
}

class _OptimizedMarkdownEditorState extends State<OptimizedMarkdownEditor> {
  late TextEditingController _controller;
  late Parser _parser;
  Document? _document;
  String _source = '';

  @override
  void initState() {
    super.initState();
    _parser = Parser();
    _controller = TextEditingController();
    _controller.addListener(_onTextChanged);
  }

  void _onTextChanged() {
    final newSource = _controller.text;
    final oldSource = _source;

    if (_document == null) {
      // First parse
      _document = _parser.parse(newSource);
    } else if (newSource.length > oldSource.length) {
      // Text inserted - use incremental parsing
      final start = oldSource.length;
      final inserted = newSource.substring(start);
      
      final result = parseIncremental(
        oldDoc: _document!,
        oldSource: oldSource,
        newSource: newSource,
        edit: EditInfo.insert(start, inserted.length),
      );
      
      _document = result.document;
    } else {
      // Text deleted or replaced - full reparse (simpler)
      _document = _parser.parse(newSource);
    }

    _source = newSource;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Row(
        children: [
          Expanded(child: TextField(controller: _controller, maxLines: null)),
          Expanded(
            child: _document != null
                ? MarkdownRenderer(document: _document!)
                : SizedBox(),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}
```

## Troubleshooting

**Q: Links appear but aren't clickable**
A: Add `onLinkTap` callback and use `url_launcher` package:

```dart
// Extend MarkdownRenderer to handle link taps
class InteractiveMarkdownRenderer extends StatelessWidget {
  final Document document;

  @override
  Widget build(BuildContext context) {
    // Render and detect link taps using GestureDetector
    return GestureDetector(
      onTap: () {
        // Handle link navigation
      },
      child: MarkdownRenderer(document: document),
    );
  }
}
```

**Q: Code blocks don't have syntax highlighting**
A: Add the `highlight` package:

```dart
// In dependencies: flutter_highlight: ^0.7.0
import 'package:flutter_highlight/flutter_highlight.dart';
import 'package:flutter_highlight/themes/atom-one-light.dart';

// In FencedCode rendering:
HighlightView(
  code.code,
  language: code.info.isEmpty ? 'plaintext' : code.info,
  theme: atomOneLightTheme,
  padding: EdgeInsets.all(12),
)
```

**Q: Preview doesn't update on every keystroke**
A: Ensure `setState()` is called in text listener:

```dart
_controller.addListener(() {
  setState(() {}); // This forces rebuild
});
```

## Run the Example

```bash
cd example
flutter run -d chrome  # or Android/iOS device
```

The example shows a split-view live markdown editor with both editing and preview panes updating in real-time.
