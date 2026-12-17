import 'package:otoban_reader_document/otoban_reader_document.dart';
import 'package:otoban_web_core/otoban_web_core.dart';
import 'package:test/test.dart';

WebArticle article({
  String title = '第一章',
  String xhtml = '<p>本文</p>',
  int chars = 100,
  List<String> images = const <String>[],
  String? author,
  String? workTitle,
}) => WebArticle(
  url: 'https://example.test/1',
  title: title,
  workKey: 'work',
  images: images,
  excerpt: '',
  paragraphs: 1,
  chars: chars,
  method: 'readability',
  charset: 'utf-8',
  contentHash: 'hash',
  xhtml: xhtml,
  author: author,
  workTitle: workTitle,
);

void main() {
  test('resolves only indexed HTTP(S) image placeholders', () {
    final String output = resolveOtobanArticleImages(
      '<img src="${kWebArticleImagePlaceholderPrefix}0">'
      '<img src="${kWebArticleImagePlaceholderPrefix}1">'
      '<img src="${kWebArticleImagePlaceholderPrefix}9">',
      <String>[
        'https://img.example.test/a.png?x=1&y="2"',
        'javascript:alert(1)',
      ],
    );
    expect(
      output,
      contains('src="https://img.example.test/a.png?x=1&amp;y=&quot;2&quot;"'),
    );
    expect(output, contains('src=""'));
    expect(RegExp('src=""').allMatches(output), hasLength(2));
  });

  test('escapes article metadata and preserves extracted body XHTML', () {
    final String body = buildOtobanReaderBody(
      article(title: '<b>章</b>', author: 'A&B', workTitle: '作品'),
      siteName: 'example.test',
    );
    expect(body, contains('<h1>&lt;b&gt;章&lt;/b&gt;</h1>'));
    expect(body, contains('<p class="otoban-reader-site">作品</p>'));
    expect(body, contains('<p class="otoban-reader-byline">A&amp;B</p>'));
    expect(body, contains('<section class="otoban-reader-body"><p>本文</p>'));
  });

  test('requires enough extracted text for reader mode', () {
    expect(otobanReaderModeAccepts(article()), isTrue);
    expect(otobanReaderModeAccepts(article(chars: 10)), isFalse);
    expect(otobanReaderModeAccepts(article(xhtml: '  ')), isFalse);
  });

  test('creates namespaced theme CSS', () {
    final String css = buildOtobanReaderCss(
      const OtobanReaderTheme(
        background: '#000000',
        text: '#ffffff',
        muted: '#888888',
        accent: '#ff0000',
        dark: true,
      ),
    );
    expect(css, contains('background:#000000!important'));
    expect(css, contains('color-scheme:dark'));
    expect(css, contains('.otoban-reader a{color:#ff0000;}'));
  });

  test('rejects CSS values that could escape the color declaration', () {
    expect(
      () => buildOtobanReaderCss(
        const OtobanReaderTheme(
          background: '#ffffff;background:url(https://bad.test)',
          text: '#000000',
          muted: '#888888',
          accent: '#ff0000',
          dark: false,
        ),
      ),
      throwsArgumentError,
    );
  });

  test(
    'JSON-quotes script payload and removes executable document content',
    () {
      final String script = buildOtobanReaderInstallScript(
        bodyHtml: '<p>"</script> </p>',
        css: 'a{color:red}',
      );
      expect(script, contains(r'<p>\"</script>'));
      expect(script, contains('script,style,link,iframe'));
      expect(script, contains("n.indexOf('on') === 0"));
      expect(script, contains("v.indexOf('javascript:') === 0"));
      expect(script, contains('replaceChildren'));
    },
  );

  test('accepts only HTTP and HTTPS page URLs', () {
    expect(
      otobanReaderModeSupportsUrl(Uri.parse('https://example.test/')),
      isTrue,
    );
    expect(
      otobanReaderModeSupportsUrl(Uri.parse('file:///etc/passwd')),
      isFalse,
    );
    expect(otobanReaderModeSupportsUrl(null), isFalse);
  });
}
