import 'package:mizchi_markdown/parser.dart';
import 'package:mizchi_markdown/types.dart';

class EditInfo {
  final int offset;
  final int oldLen;
  final int newLen;

  EditInfo({
    required this.offset,
    required this.oldLen,
    required this.newLen,
  });

  factory EditInfo.insert(int offset, int len) {
    return EditInfo(offset: offset, oldLen: 0, newLen: len);
  }

  factory EditInfo.delete(int offset, int len) {
    return EditInfo(offset: offset, oldLen: len, newLen: 0);
  }

  factory EditInfo.replace(int offset, int oldLen, int newLen) {
    return EditInfo(offset: offset, oldLen: oldLen, newLen: newLen);
  }
}

class IncrementalResult {
  final Document document;
  final int reusedBefore;
  final int reparsed;
  final int reusedAfter;

  IncrementalResult({
    required this.document,
    required this.reusedBefore,
    required this.reparsed,
    required this.reusedAfter,
  });
}

IncrementalResult parseIncremental({
  required Document oldDoc,
  required String oldSource,
  required String newSource,
  required EditInfo edit,
}) {
  final oldBlocks = oldDoc.children;
  final affectedRange = findAffectedRange(oldBlocks, edit);
  final beforeIdx = affectedRange.$1;
  final afterIdx = affectedRange.$2;
  final reparseStart = beforeIdx > 0
      ? oldBlocks[beforeIdx - 1].span.to
      : (oldDoc.frontmatter?.span.to ?? 0);
  final reparseEndOld = afterIdx < oldBlocks.length
      ? oldBlocks[afterIdx].span.from
      : oldSource.length;
  final delta = edit.newLen - edit.oldLen;
  final reparseEndNew = reparseEndOld + delta;
  final reparseRegion = newSource.substring(
    reparseStart,
    clampInt(reparseEndNew, reparseStart, newSource.length),
  );
  final regionResult = parse(reparseRegion);
  final newBlocksRaw = regionResult.document.children;
  final newBlocks = adjustSpans(newBlocksRaw, reparseStart);
  final finalBlocks = <Block>[];
  finalBlocks.addAll(oldBlocks.sublist(0, beforeIdx));
  final reusedBefore = beforeIdx;
  finalBlocks.addAll(newBlocks);
  final reparsed = newBlocks.length;
  final reusedAfterCount = oldBlocks.length - afterIdx;
  for (var i = afterIdx; i < oldBlocks.length; i++) {
    finalBlocks.add(shiftBlockSpan(oldBlocks[i], delta));
  }
  final newDoc = Document(
    frontmatter: oldDoc.frontmatter,
    children: finalBlocks,
    span: Span(0, newSource.length),
  );
  return IncrementalResult(
    document: newDoc,
    reusedBefore: reusedBefore,
    reparsed: reparsed,
    reusedAfter: reusedAfterCount,
  );
}

(int, int) findAffectedRange(List<Block> blocks, EditInfo edit) {
  final editStart = edit.offset;
  final editEnd = edit.offset + edit.oldLen;
  int firstAffected = blocks.length;
  int firstUnaffected = blocks.length;
  for (var i = 0; i < blocks.length; i++) {
    final block = blocks[i];
    final span = block.span;
    if (span.to > editStart && span.from < editEnd) {
      if (firstAffected == blocks.length) firstAffected = i;
      firstUnaffected = i + 1;
    } else if (span.from >= editEnd) {
      if (firstUnaffected == blocks.length || firstUnaffected <= i) {
        firstUnaffected = i;
      }
      break;
    }
  }
  if (firstAffected == blocks.length) {
    for (var i = 0; i < blocks.length; i++) {
      final span = blocks[i].span;
      if (span.from > editStart) {
        firstAffected = i;
        firstUnaffected = i;
        break;
      }
      if (span.to >= editStart) {
        firstAffected = i;
        firstUnaffected = i + 1;
        break;
      }
    }
  }
  return (firstAffected, firstUnaffected);
}

List<Block> adjustSpans(List<Block> blocks, int offset) {
  return blocks.map((b) => shiftBlockSpan(b, offset)).toList();
}

Block shiftBlockSpan(Block block, int delta) {
  final newSpan = Span(block.span.from + delta, block.span.to + delta);

  if (block is ThematicBreak) {
    return ThematicBreak(
      marker: block.marker,
      count: block.count,
      span: newSpan,
      leadingTrivia: block.leadingTrivia,
      trailingTrivia: block.trailingTrivia,
    );
  } else if (block is Heading) {
    return Heading(
      level: block.level,
      style: block.style,
      children: block.children,
      closingHashes: block.closingHashes,
      span: newSpan,
      leadingTrivia: block.leadingTrivia,
      trailingTrivia: block.trailingTrivia,
    );
  } else if (block is Paragraph) {
    return Paragraph(
      children: block.children,
      span: newSpan,
      leadingTrivia: block.leadingTrivia,
      trailingTrivia: block.trailingTrivia,
    );
  } else if (block is FencedCode) {
    return FencedCode(
      fenceMarker: block.fenceMarker,
      fenceLength: block.fenceLength,
      info: block.info,
      code: block.code,
      indent: block.indent,
      span: newSpan,
      leadingTrivia: block.leadingTrivia,
      trailingTrivia: block.trailingTrivia,
    );
  } else if (block is IndentedCode) {
    return IndentedCode(
      code: block.code,
      span: newSpan,
      leadingTrivia: block.leadingTrivia,
      trailingTrivia: block.trailingTrivia,
    );
  } else if (block is Blockquote) {
    return Blockquote(
      children: block.children,
      span: newSpan,
      leadingTrivia: block.leadingTrivia,
      trailingTrivia: block.trailingTrivia,
    );
  } else if (block is BulletList) {
    return BulletList(
      marker: block.marker,
      tight: block.tight,
      items: block.items, // giả sử ListItem có copy()
      span: newSpan,
      leadingTrivia: block.leadingTrivia,
      trailingTrivia: block.trailingTrivia,
    );
  } else if (block is OrderedList) {
    return OrderedList(
      start: block.start,
      delimiter: block.delimiter,
      tight: block.tight,
      items: block.items,
      span: newSpan,
      leadingTrivia: block.leadingTrivia,
      trailingTrivia: block.trailingTrivia,
    );
  } else if (block is Table) {
    return Table(
      header: block.header,
      alignments: block.alignments,
      rows: block.rows,
      span: newSpan,
      leadingTrivia: block.leadingTrivia,
      trailingTrivia: block.trailingTrivia,
    );
  } else if (block is HtmlBlock) {
    return HtmlBlock(
      html: block.html,
      span: newSpan,
      leadingTrivia: block.leadingTrivia,
      trailingTrivia: block.trailingTrivia,
    );
  } else if (block is BlankLines) {
    return BlankLines(
      count: block.count,
      span: newSpan,
    );
  } else if (block is FootnoteDefinition) {
    return FootnoteDefinition(
      label: block.label,
      children: block.children,
      span: newSpan,
      leadingTrivia: block.leadingTrivia,
      trailingTrivia: block.trailingTrivia,
    );
  } else {
    throw UnimplementedError('Unknown Block type: ${block.runtimeType}');
  }
}


int clampInt(int value, int min, int max) {
  if (value < min) return min;
  if (value > max) return max;
  return value;
}
