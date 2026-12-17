import 'package:otoban_web_core/otoban_web_core.dart';
import 'package:test/test.dart';

void main() {
  test('exposes the extracted article model through the Otoban package', () {
    const article = WebArticle(
      url: 'https://example.test/chapter',
      title: 'A chapter',
      workKey: 'work',
      images: <String>[],
      excerpt: 'Text',
      paragraphs: 1,
      chars: 4,
      method: 'density',
      charset: 'utf-8',
      contentHash: 'hash',
      xhtml: '<p>Text</p>',
    );

    expect(article.title, 'A chapter');
    expect(article.xhtml, '<p>Text</p>');
  });
}
