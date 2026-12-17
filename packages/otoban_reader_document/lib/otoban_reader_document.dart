/// Article document construction for Otoban reader-mode hosts.
///
/// The source behavior is adapted from Fushi's web reader document builder.
/// The original implementation and license are retained under
/// `upstream/fushi/`.
library;

import 'dart:convert';

import 'package:otoban_web_core/otoban_web_core.dart';

const int kOtobanReaderModeMinChars = 40;

/// CSS colors selected by the host application.
class OtobanReaderTheme {
  const OtobanReaderTheme({
    required this.background,
    required this.text,
    required this.muted,
    required this.accent,
    required this.dark,
  });

  final String background;
  final String text;
  final String muted;
  final String accent;
  final bool dark;
}

bool otobanReaderModeAccepts(WebArticle article) =>
    article.xhtml.trim().isNotEmpty &&
    article.chars >= kOtobanReaderModeMinChars;

final RegExp _imagePlaceholder = RegExp(
  '(src\\s*=\\s*)(["\'])'
  '${RegExp.escape(kWebArticleImagePlaceholderPrefix)}(\\d+)\\2',
);

String _escapeAttribute(String value) =>
    const HtmlEscape(HtmlEscapeMode.attribute).convert(value);

String _escapeText(String value) =>
    const HtmlEscape(HtmlEscapeMode.element).convert(value);

String _cssColor(String value) {
  final bool isHexColor = RegExp(
    r'^#(?:[0-9a-fA-F]{3,4}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$',
  ).hasMatch(value);
  if (!isHexColor) {
    throw ArgumentError.value(value, 'color', 'Expected a CSS hex color.');
  }
  return value;
}

/// Replaces only indexed Fushi image placeholders with absolute HTTP(S) URLs.
/// Invalid indexes and non-web schemes leave the image source empty.
String resolveOtobanArticleImages(String xhtml, List<String> images) =>
    xhtml.replaceAllMapped(_imagePlaceholder, (Match match) {
      final int? index = int.tryParse(match.group(3)!);
      final String? raw = index != null && index < images.length
          ? images[index]
          : null;
      final Uri? uri = raw == null ? null : Uri.tryParse(raw);
      final bool allowed =
          uri != null && (uri.scheme == 'http' || uri.scheme == 'https');
      return '${match.group(1)}"${allowed ? _escapeAttribute(raw!) : ''}"';
    });

/// Builds the body fragment used by the WebView host's reader-mode document.
String buildOtobanReaderBody(WebArticle article, {String? siteName}) {
  final StringBuffer output = StringBuffer(
    '<article class="otoban-reader"><header>',
  );
  final String site = (article.workTitle ?? siteName ?? '').trim();
  if (site.isNotEmpty && site != article.title.trim()) {
    output.write('<p class="otoban-reader-site">${_escapeText(site)}</p>');
  }
  final String title = article.title.trim();
  if (title.isNotEmpty) output.write('<h1>${_escapeText(title)}</h1>');
  final String? author = article.author?.trim();
  if (author != null && author.isNotEmpty) {
    output.write('<p class="otoban-reader-byline">${_escapeText(author)}</p>');
  }
  output
    ..write('</header><section class="otoban-reader-body">')
    ..write(resolveOtobanArticleImages(article.xhtml, article.images))
    ..write('</section></article>');
  return output.toString();
}

/// Builds namespaced reader CSS from the host's resolved theme colors.
String buildOtobanReaderCss(OtobanReaderTheme theme) {
  final String background = _cssColor(theme.background);
  final String text = _cssColor(theme.text);
  final String muted = _cssColor(theme.muted);
  final String accent = _cssColor(theme.accent);
  return 'html[data-otoban-reader]{background:$background!important;'
      'color-scheme:${theme.dark ? 'dark' : 'light'};}'
      'html[data-otoban-reader] body{margin:0 auto!important;'
      'padding:24px 20px 96px!important;max-width:42em!important;'
      'background:$background!important;color:$text!important;'
      'font-family:"Hiragino Mincho ProN","Yu Mincho","Noto Serif JP",'
      '"Noto Serif CJK JP",serif!important;font-size:1.1rem;line-height:1.9;'
      'overflow-wrap:anywhere;writing-mode:horizontal-tb!important;}'
      '.otoban-reader-site{color:$muted;font-size:.85em;margin:0 0 .4em;}'
      '.otoban-reader h1{font-size:1.5em;line-height:1.45;margin:0 0 .4em;}'
      '.otoban-reader-byline{color:$muted;font-size:.9em;margin:0 0 1.6em;}'
      '.otoban-reader p{margin:0 0 1em;}'
      '.otoban-reader img{max-width:100%;height:auto;display:block;margin:1em auto;}'
      '.otoban-reader a{color:$accent;}'
      '.otoban-reader blockquote{margin:0 0 1em;padding-left:1em;'
      'border-left:3px solid $accent;color:$muted;}'
      '.otoban-reader pre{white-space:pre-wrap;}'
      '.otoban-reader table{border-collapse:collapse;max-width:100%;}'
      '.otoban-reader td,.otoban-reader th{border:1px solid $muted;'
      'padding:.2em .5em;}';
}

/// Produces a script that installs a sanitized body fragment into the current page.
/// The host must retain the original URL and reload it when reader mode exits.
String buildOtobanReaderInstallScript({
  required String bodyHtml,
  required String css,
}) =>
    '''
(function(html, css){
  var doc = new DOMParser().parseFromString(
    '<!DOCTYPE html><html><body>' + html + '</body></html>', 'text/html');
  var bad = doc.body.querySelectorAll('script,style,link,iframe,frame,frameset,'
    + 'object,embed,form,input,button,textarea,select,meta,base,noscript,'
    + 'template,svg,math,video,audio');
  for (var i = 0; i < bad.length; i++) bad[i].remove();
  var all = doc.body.querySelectorAll('*');
  for (var j = 0; j < all.length; j++) {
    var el = all[j], attrs = Array.prototype.slice.call(el.attributes);
    for (var k = 0; k < attrs.length; k++) {
      var n = attrs[k].name.toLowerCase(), v = String(attrs[k].value).trim()
        .toLowerCase();
      if (n.indexOf('on') === 0 || n === 'style' || n === 'srcset' ||
          ((n === 'href' || n === 'src') &&
            (v.indexOf('javascript:') === 0 || v.indexOf('data:') === 0))) {
        el.removeAttribute(attrs[k].name);
      }
    }
  }
  var sheets = document.querySelectorAll('style,link[rel~="stylesheet"]');
  for (var s = 0; s < sheets.length; s++) {
    if (String(sheets[s].id || '').indexOf('otoban-') !== 0) sheets[s].remove();
  }
  var root = document.documentElement;
  root.removeAttribute('style');
  root.setAttribute('data-otoban-reader', '1');
  var body = document.body || root.appendChild(document.createElement('body'));
  var battrs = Array.prototype.slice.call(body.attributes);
  for (var b = 0; b < battrs.length; b++) body.removeAttribute(battrs[b].name);
  var nodes = [];
  for (var c = doc.body.firstChild; c; c = c.nextSibling) {
    nodes.push(document.importNode(c, true));
  }
  body.replaceChildren.apply(body, nodes);
  if (!document.querySelector('meta[name="viewport"]')) {
    var vp = document.createElement('meta');
    vp.name = 'viewport';
    vp.content = 'width=device-width, initial-scale=1';
    (document.head || root).appendChild(vp);
  }
  var st = document.getElementById('otoban-reader-css');
  if (!st) {
    st = document.createElement('style');
    st.id = 'otoban-reader-css';
    (document.head || root).appendChild(st);
  }
  st.textContent = css;
  window.scrollTo(0, 0);
  return true;
})(${jsonEncode(bodyHtml)}, ${jsonEncode(css)});
''';

bool otobanReaderModeSupportsUrl(Uri? url) =>
    url != null && (url.scheme == 'http' || url.scheme == 'https');
