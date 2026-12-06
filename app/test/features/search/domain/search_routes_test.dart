import 'package:dzeroth/features/search/domain/explore_tab.dart';
import 'package:dzeroth/features/search/domain/search_routes.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('exploreTagOfLink accepts one hashtag and nothing else', () {
    expect(exploreTagOfLink('go'), 'go');
    expect(exploreTagOfLink('Go'), 'go');
    expect(exploreTagOfLink(null), isNull);
    expect(exploreTagOfLink(''), isNull);
    expect(exploreTagOfLink('two words'), isNull);
    expect(exploreTagOfLink('@bob'), isNull);
  });

  test('exploreForYouLocation is the link exploreTabOfLink reads', () {
    final tab = Uri.parse(exploreForYouLocation).queryParameters['tab'];
    expect(exploreTabOfLink(tab), ExploreTab.forYou);
  });

  test('searchResultsLocation encodes the query and the optional tab', () {
    expect(searchResultsLocation('#go'), '/search?q=%23go');
    expect(
      searchResultsLocation('#go', tab: 'latest'),
      '/search?q=%23go&tab=latest',
    );
  });
}
