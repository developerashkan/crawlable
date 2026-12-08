import 'package:flutter/semantics.dart';

import 'directives.dart';
import 'html_escape.dart';

/// The HTML made from one semantics tree, with facts about it that the
/// prerenderer reports and checks.
class SemanticsHtml {
  /// Creates a result.
  const SemanticsHtml({
    required this.html,
    required this.links,
    required this.headings,
    required this.words,
    required this.direction,
    required this.imagesWithoutSource,
  });

  /// The body HTML, indented, without a wrapping element.
  final String html;

  /// Every link target found, in document order, as written in the app.
  final List<String> links;

  /// The heading levels found, in document order (1 for `<h1>`, ...).
  final List<int> headings;

  /// The number of words of text.
  final int words;

  /// `rtl` when most of the text runs right to left, otherwise `ltr`.
  final String direction;

  /// Images that have a description but no URL. Wrap them in `Seo.image` to
  /// give them one.
  final int imagesWithoutSource;

  /// A JSON form, as passed from the app to the CLI.
  Map<String, Object?> toJson() => <String, Object?>{
    'html': html,
    'links': links,
    'headings': headings,
    'words': words,
    'direction': direction,
    'imagesWithoutSource': imagesWithoutSource,
  };
}

const Map<SemanticsRole, String> _roleTags = <SemanticsRole, String>{
  SemanticsRole.list: 'ul',
  SemanticsRole.listItem: 'li',
  SemanticsRole.table: 'table',
  SemanticsRole.row: 'tr',
  SemanticsRole.cell: 'td',
  SemanticsRole.columnHeader: 'th',
  SemanticsRole.navigation: 'nav',
  SemanticsRole.main: 'main',
  SemanticsRole.complementary: 'aside',
  SemanticsRole.contentInfo: 'footer',
  SemanticsRole.region: 'section',
  SemanticsRole.form: 'form',
  SemanticsRole.dialog: 'section',
  SemanticsRole.alertDialog: 'section',
};

/// Tags that `Seo.region` may ask for.
const Set<String> allowedRegionTags = <String>{
  'article', 'aside', 'blockquote', 'figure', 'figcaption', 'footer', 'header', 'main', 'nav', 'section', //
  'ul', 'ol', 'li', 'dl', 'dt', 'dd', 'table', 'thead', 'tbody', 'tr', 'td', 'th', 'p', 'div', 'span',
  'strong', 'em', 'code', 'pre', 'address', 'time', 'mark', 'small', 'details', 'summary',
};

/// Turns a semantics tree into semantic HTML.
///
/// The tree is the one Flutter already builds for screen readers, so the
/// HTML follows what the user actually sees: headings stay headings, links
/// keep their URLs, lists stay lists, and text keeps its reading order and
/// direction. Values typed into text fields are never written.
SemanticsHtml semanticsToHtml(SemanticsNode root) {
  return _Writer(root).write();
}

class _Item {
  _Item(this.node, this.data);
  final SemanticsNode node;
  final SemanticsData data;
}

class _Writer {
  _Writer(this.root);

  final SemanticsNode root;
  final StringBuffer _out = StringBuffer();
  final List<String> _links = <String>[];
  final List<int> _headings = <int>[];
  int _words = 0;
  int _imagesWithoutSource = 0;
  late final TextDirection _documentDirection;

  SemanticsHtml write() {
    _documentDirection = _majorityDirection();
    _node(root, 0);
    return SemanticsHtml(
      html: _out.toString().trimRight(),
      links: _links,
      headings: _headings,
      words: _words,
      direction: _documentDirection == TextDirection.rtl ? 'rtl' : 'ltr',
      imagesWithoutSource: _imagesWithoutSource,
    );
  }

  TextDirection _majorityDirection() {
    int rtl = 0;
    int ltr = 0;
    void visit(SemanticsNode node) {
      final SemanticsData data = node.getSemanticsData();
      final int length = data.label.length + data.value.length;
      if (length > 0) {
        if (data.textDirection == TextDirection.rtl) {
          rtl += length;
        } else if (data.textDirection == TextDirection.ltr) {
          ltr += length;
        }
      }
      for (final SemanticsNode child in _children(node)) {
        visit(child);
      }
    }

    visit(root);
    return rtl > ltr ? TextDirection.rtl : TextDirection.ltr;
  }

  static List<SemanticsNode> _children(SemanticsNode node) {
    return <SemanticsNode>[
      for (final SemanticsNode child in node.debugListChildrenInOrder(DebugSemanticsDumpOrder.traversalOrder))
        if (!child.isMergedIntoParent) child,
    ];
  }

  void _line(int depth, String text) {
    _out
      ..write('  ' * depth)
      ..writeln(text);
  }

  String _dirAttribute(SemanticsData data) {
    final TextDirection? direction = data.textDirection;
    if (direction == null || direction == _documentDirection) {
      return '';
    }
    return direction == TextDirection.rtl ? ' dir="rtl"' : ' dir="ltr"';
  }

  String _text(SemanticsData data) {
    final StringBuffer text = StringBuffer(data.label.trim());
    final bool isField = data.flagsCollection.isTextField;
    if (!isField && data.value.trim().isNotEmpty && data.value.trim() != data.label.trim()) {
      if (text.isNotEmpty) {
        text.write(' ');
      }
      text.write(data.value.trim());
    }
    if (text.isEmpty && data.tooltip.trim().isNotEmpty) {
      text.write(data.tooltip.trim());
    }
    return text.toString();
  }

  void _countWords(String text) {
    _words += text.split(RegExp(r'\s+')).where((String w) => w.isNotEmpty).length;
  }

  String _inlineText(String text) {
    _countWords(text);
    return escapeText(text).replaceAll('\n', '<br>');
  }

  /// A node whose children are all plain text and links, with no structure of
  /// their own, is one paragraph: rich text with link spans comes out like
  /// this, and it should read as one line, not as separate blocks.
  bool _isInlineGroup(List<_Item> children) {
    if (children.length < 2) {
      return false;
    }
    bool hasLink = false;
    for (final _Item child in children) {
      if (_children(child.node).isNotEmpty) {
        return false;
      }
      final SemanticsData data = child.data;
      final SemanticsFlags flags = data.flagsCollection;
      if (flags.isHeader || flags.isButton || flags.isTextField || flags.isImage || data.role != SemanticsRole.none) {
        return false;
      }
      if (decodeDirectives(data.identifier).isNotEmpty) {
        return false;
      }
      if (data.linkUrl != null || flags.isLink) {
        hasLink = true;
      }
    }
    return hasLink;
  }

  String _inline(_Item item) {
    final SemanticsData data = item.data;
    final String text = _inlineText(_text(data));
    final Uri? url = data.linkUrl;
    if (url != null) {
      _links.add(url.toString());
      return '<a href="${escapeAttribute(url.toString())}"${_dirAttribute(data)}>$text</a>';
    }
    final String dir = _dirAttribute(data);
    return dir.isEmpty ? text : '<span$dir>$text</span>';
  }

  void _childrenOf(SemanticsNode node, int depth) {
    final List<_Item> children = <_Item>[
      for (final SemanticsNode child in _children(node)) _Item(child, child.getSemanticsData()),
    ];
    if (_isInlineGroup(children)) {
      final String joined = children.map(_inline).join();
      _line(depth, '<p>${joined.trim()}</p>');
      return;
    }
    for (final _Item child in children) {
      _node(child.node, depth, child.data);
    }
  }

  /// A leaf that is only text: plain text or a button's caption. Inside a
  /// link, heading or list item it reads as that element's text.
  bool _isTextLeaf(_Item item) {
    if (_children(item.node).isNotEmpty) {
      return false;
    }
    final SemanticsData data = item.data;
    final SemanticsFlags flags = data.flagsCollection;
    return !flags.isHeader &&
        !flags.isTextField &&
        !flags.isImage &&
        !flags.isObscured &&
        data.linkUrl == null &&
        data.role == SemanticsRole.none &&
        decodeDirectives(data.identifier).isEmpty &&
        _text(data).isNotEmpty;
  }

  void _wrap(String tag, String attributes, SemanticsNode node, SemanticsData data, int depth) {
    final String text = _text(data);
    final List<SemanticsNode> kids = _children(node);
    if (kids.isEmpty) {
      _line(depth, '<$tag$attributes>${_inlineText(text)}</$tag>');
      return;
    }
    if (text.isEmpty && kids.length == 1) {
      final _Item only = _Item(kids.single, kids.single.getSemanticsData());
      if (_isTextLeaf(only)) {
        _line(depth, '<$tag$attributes>${_inline(only)}</$tag>');
        return;
      }
    }
    _line(depth, '<$tag$attributes>');
    if (text.isNotEmpty) {
      _line(depth + 1, _inlineText(text));
    }
    _childrenOf(node, depth + 1);
    _line(depth, '</$tag>');
  }

  void _node(SemanticsNode node, int depth, [SemanticsData? known]) {
    final SemanticsData data = known ?? node.getSemanticsData();
    final SemanticsFlags flags = data.flagsCollection;
    final Map<String, String> directives = decodeDirectives(data.identifier);
    final String dir = _dirAttribute(data);

    if (directives.containsKey('skip') || flags.isObscured) {
      return;
    }

    final String? rawId = directives['raw'];
    if (rawId != null) {
      final String? raw = rawHtmlRegistry[rawId];
      if (raw != null) {
        _countWords(raw.replaceAll(RegExp(r'<[^>]*>'), ' '));
        for (final RegExpMatch m in RegExp(r'''<a\s[^>]*href\s*=\s*["']([^"']+)["']''').allMatches(raw)) {
          _links.add(m.group(1)!);
        }
        for (final RegExpMatch m in RegExp(r'<h([1-6])[\s>]').allMatches(raw)) {
          _headings.add(int.parse(m.group(1)!));
        }
        for (final String line in raw.trim().split('\n')) {
          _line(depth, line);
        }
      }
      return;
    }

    final String? imageSource = directives['img'];
    if (imageSource != null) {
      final String alt = _text(data);
      _countWords(alt);
      _line(depth, '<img src="${escapeAttribute(imageSource)}" alt="${escapeAttribute(alt)}"$dir>');
      return;
    }

    final String? regionTag = directives['tag'];
    if (regionTag != null && allowedRegionTags.contains(regionTag)) {
      _wrap(regionTag, dir, node, data, depth);
      return;
    }

    final Uri? url = data.linkUrl;
    if (url != null) {
      _links.add(url.toString());
      _wrap('a', ' href="${escapeAttribute(url.toString())}"$dir', node, data, depth);
      return;
    }

    if (flags.isHeader) {
      final int level = data.headingLevel == 0 ? 2 : data.headingLevel;
      _headings.add(level);
      _wrap('h$level', dir, node, data, depth);
      return;
    }

    if (flags.isTextField) {
      final String label = data.label.trim().isNotEmpty ? data.label.trim() : data.hint.trim();
      if (label.isNotEmpty) {
        _line(depth, '<label$dir>${_inlineText(label)}</label>');
      }
      return;
    }

    final String? roleTag = _roleTags[data.role];
    if (roleTag != null) {
      _wrap(roleTag, dir, node, data, depth);
      return;
    }

    if (flags.isImage) {
      final String alt = _text(data);
      if (alt.isNotEmpty) {
        _imagesWithoutSource++;
        _countWords(alt);
        _line(depth, '<span role="img" aria-label="${escapeAttribute(alt)}"$dir></span>');
      }
      _childrenOf(node, depth);
      return;
    }

    if (flags.isButton) {
      _wrap('button', dir, node, data, depth);
      return;
    }

    final String text = _text(data);
    if (text.isNotEmpty) {
      _line(depth, '<p$dir>${_inlineText(text)}</p>');
    }
    _childrenOf(node, depth);
  }
}
