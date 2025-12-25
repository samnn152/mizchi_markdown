import 'package:mizchi_markdown/scanner.dart';
import 'package:mizchi_markdown/types.dart';

part 'block_parser.dart';
part 'inline_parser.dart';

class ParseResult {
  final Document document;
  final List<LinkDefinition> definitions;

  const ParseResult({required this.document, this.definitions = const []});
}

ParseResult parse(String source, [bool strict = false]) {
  final scanner = Scanner(source);
  final parser = _BlockParser(scanner, strict);
  return parser.parseDocument();
}
