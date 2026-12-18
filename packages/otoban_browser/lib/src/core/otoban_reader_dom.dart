import 'dart:convert';

import 'package:otoban_web_core/otoban_web_core.dart';

/// A minimal fallback for hosts without the optional native article library.
/// Return bounded, structured data instead of copying the site's HTML or CSS.
const String kOtobanReaderDomScript = r'''
(function() {
  var main = document.querySelector('[itemprop="articleBody"]') ||
    document.querySelector('article') ||
    document.querySelector('main,[role="main"]');
  var root = main || document.body;
  if (!root) return null;
  var ignore = 'nav,aside,footer,form,dialog,[hidden],[aria-hidden="true"],' +
    '[role="navigation"],[role="complementary"],[role="banner"],' +
    '.related,.recommendations,.advertisement,.comments';
  var title = root.querySelector('h1');
  var blocks = [], length = 0;
  var nodes = root.querySelectorAll('p,pre,h2,h3,li,blockquote,img');
  for (var i = 0; i < nodes.length && i < 5000 && length < 250000; i++) {
    var node = nodes[i];
    if (node.closest(ignore)) continue;
    if (node.tagName === 'IMG') {
      var src = node.currentSrc || node.src;
      if (src && src.length < 4096 && /^https?:\/\//i.test(src)) {
        blocks.push(['img', src]);
      }
      continue;
    }
    if (node.querySelector('p,pre,h2,h3,li,blockquote')) continue;
    var text = (node.innerText || '').trim().slice(0, 250000 - length);
    if (!text) continue;
    length += text.length;
    blocks.push([node.tagName.toLowerCase(), text]);
  }
  if (!length && main) {
    var clone = main.cloneNode(true);
    clone.querySelectorAll(ignore + ',script,style,noscript,template,h1')
      .forEach(function(node) { node.remove(); });
    blocks.push(['p', clone.textContent.trim().slice(0, 250000)]);
  }
  return JSON.stringify({
    title: ((title && title.innerText) || document.title || '').slice(0, 512),
    blocks: blocks
  });
})()
''';

WebArticle otobanReaderDomArticle(Object? raw, Uri url) {
  if (raw is! String || raw.length > 2000000) throw const FormatException();
  final data = jsonDecode(raw);
  if (data is! Map || data['blocks'] is! List) throw const FormatException();
  const escape = HtmlEscape(HtmlEscapeMode.element);
  final body = StringBuffer();
  final images = <String>[];
  var chars = 0;
  var paragraphs = 0;
  for (final block in (data['blocks'] as List).take(5000)) {
    if (block case [String tag, String value]) {
      if (tag == 'img') {
        final uri = Uri.tryParse(value);
        if (uri == null ||
            !{'http', 'https'}.contains(uri.scheme) ||
            uri.host.isEmpty ||
            uri.userInfo.isNotEmpty ||
            images.length >= 200) {
          continue;
        }
        body.write(
          '<img src="$kWebArticleImagePlaceholderPrefix${images.length}"/>',
        );
        images.add(uri.toString());
        continue;
      }
      final element = const {'h2', 'h3', 'pre', 'blockquote'}.contains(tag)
          ? tag
          : 'p';
      final text = value.trim();
      if (text.isEmpty) continue;
      chars += text.runes.length;
      paragraphs++;
      body.write('<$element>${escape.convert(text)}</$element>');
    }
  }
  return WebArticle(
    url: url.toString(),
    title: data['title'] is String ? data['title'] as String : '',
    workKey: '',
    images: images,
    excerpt: '',
    paragraphs: paragraphs,
    chars: chars,
    method: 'semantic-dom',
    charset: 'utf-8',
    contentHash: '',
    xhtml: body.toString(),
  );
}
