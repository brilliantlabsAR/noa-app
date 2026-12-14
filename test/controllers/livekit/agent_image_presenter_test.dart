import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/controllers/livekit/agent_image_presenter.dart';

void main() {
  group('AgentImageEvent.tryParse', () {
    test('search_image payload (agent test run 2026-10-23)', () {
      final image = AgentImageEvent.tryParse({
        'type': 'search_image',
        'query': 'current status of Yemen conflict October 2026',
        'image_url': 'https://www.aljazeera.com/wp-content/uploads/2026/10/map.png?w=770',
        'source_page_url':
            'https://www.aljazeera.com/news/2026/10/20/yemen-maps',
        'source': 'aljazeera.com',
        'title': 'Yemen: Maps show 10 years of changing control',
        'width': 770,
        'height': 963,
      });
      expect(image, isNotNull);
      expect(image!.url, startsWith('https://www.aljazeera.com/'));
      expect(image.source, 'aljazeera.com');
      expect(
        image.sourcePageUrl,
        'https://www.aljazeera.com/news/2026/10/20/yemen-maps',
      );
      expect(image.title, 'Yemen: Maps show 10 years of changing control');
      expect(image.caption, isNull);
      expect(image.width, 770);
      expect(image.height, 963);
    });

    test('null or bad width/height are left out', () {
      final image = AgentImageEvent.tryParse({
        'image_url': 'https://a.com/x.jpg',
        'width': null,
        'height': 0,
      });
      expect(image!.width, isNull);
      expect(image.height, isNull);
    });

    test('a non-web source page is not linked', () {
      final image = AgentImageEvent.tryParse({
        'image_url': 'https://example.com/a.png',
        'source_page_url': 'javascript:alert(1)',
      });
      expect(image!.sourcePageUrl, isNull);
    });

    test('reads url, caption and source; ignores extra fields', () {
      final event = AgentImageEvent.tryParse({
        'type': 'image',
        'url': ' https://img.example.com/squirrel.jpg?sig=abc ',
        'caption': ' Red-tailed squirrel ',
        'source': 'image_search',
        'id': 'x1',
        'unknown': 42,
      })!;
      expect(event.url, 'https://img.example.com/squirrel.jpg?sig=abc');
      expect(event.caption, 'Red-tailed squirrel');
      expect(event.source, 'image_search');
      expect(event.logLabel, 'img.example.com/squirrel.jpg');
    });

    test('missing, non-string or non-http(s) url is ignored', () {
      expect(AgentImageEvent.tryParse({'type': 'image'}), isNull);
      expect(AgentImageEvent.tryParse({'url': 42}), isNull);
      expect(AgentImageEvent.tryParse({'url': 'ftp://a.com/x.jpg'}), isNull);
      expect(AgentImageEvent.tryParse({'url': 'file:///x.jpg'}), isNull);
      expect(AgentImageEvent.tryParse({'url': 'not a url'}), isNull);
    });

    test('empty caption is null; a long one is cut', () {
      expect(
        AgentImageEvent.tryParse({'url': 'https://a.com/x.png', 'caption': ' '})
            ?.caption,
        isNull,
      );
      final long = 'a' * 300;
      final caption = AgentImageEvent.tryParse({
        'url': 'https://a.com/x.png',
        'caption': long,
      })!.caption!;
      expect(caption.length, AgentImageEvent.maxCaptionLength);
      expect(caption.endsWith('…'), isTrue);
    });
  });

  group('presentOnGlass', () {
    const hold = Duration(seconds: 6);
    const poll = Duration(milliseconds: 250);

    test('shown, held, then released', () {
      fakeAsync((async) {
        var shows = 0;
        var releases = 0;
        var done = false;
        AgentImagePresenter.presentOnGlass(
          show: () async {
            shows++;
            return true;
          },
          isOnGlass: () => true,
          release: () async => releases++,
          wanted: () => true,
          holdFor: hold,
          poll: poll,
        ).then((_) => done = true);
        async.elapse(const Duration(seconds: 5));
        expect(releases, 0);
        async.elapse(const Duration(seconds: 2));
        expect(shows, 1);
        expect(releases, 1);
        expect(done, isTrue);
      });
    });

    test('kept up while Noa speaks past the hold', () {
      fakeAsync((async) {
        var releases = 0;
        var speaking = true;
        AgentImagePresenter.presentOnGlass(
          show: () async => true,
          isOnGlass: () => true,
          release: () async => releases++,
          wanted: () => true,
          keepWhile: () => speaking,
          holdFor: hold,
          poll: poll,
        );
        async.elapse(const Duration(seconds: 15));
        expect(releases, 0);
        speaking = false;
        async.elapse(const Duration(milliseconds: 300));
        expect(releases, 1);
      });
    });

    test('taken early: shown once more', () {
      fakeAsync((async) {
        var shows = 0;
        var releases = 0;
        var onGlass = true;
        AgentImagePresenter.presentOnGlass(
          show: () async {
            shows++;
            onGlass = true;
            return true;
          },
          isOnGlass: () => onGlass,
          release: () async => releases++,
          wanted: () => true,
          holdFor: hold,
          poll: poll,
        );
        async.elapse(const Duration(seconds: 1));
        onGlass = false; // reply took the glass after 1 s
        async.elapse(const Duration(milliseconds: 300));
        expect(shows, 2);
        async.elapse(const Duration(seconds: 7));
        expect(releases, 1);
      });
    });

    test('replaced late or twice: no further show, no release', () {
      fakeAsync((async) {
        var shows = 0;
        var releases = 0;
        var onGlass = true;
        AgentImagePresenter.presentOnGlass(
          show: () async {
            shows++;
            onGlass = true;
            return true;
          },
          isOnGlass: () => onGlass,
          release: () async => releases++,
          wanted: () => true,
          holdFor: hold,
          poll: poll,
        );
        async.elapse(const Duration(seconds: 4));
        onGlass = false; // on screen 4 s: long enough
        async.elapse(const Duration(seconds: 10));
        expect(shows, 1);
        expect(releases, 0);
      });
    });

    test('not shown: nothing to release', () {
      fakeAsync((async) {
        var releases = 0;
        AgentImagePresenter.presentOnGlass(
          show: () async => false,
          isOnGlass: () => false,
          release: () async => releases++,
          wanted: () => true,
          holdFor: hold,
          poll: poll,
        );
        async.elapse(const Duration(seconds: 10));
        expect(releases, 0);
      });
    });

    test('a newer image takes over: the older one stops without release', () {
      fakeAsync((async) {
        var releases = 0;
        var wanted = true;
        AgentImagePresenter.presentOnGlass(
          show: () async => true,
          isOnGlass: () => true,
          release: () async => releases++,
          wanted: () => wanted,
          holdFor: hold,
          poll: poll,
        );
        async.elapse(const Duration(seconds: 2));
        wanted = false;
        async.elapse(const Duration(seconds: 10));
        expect(releases, 0);
      });
    });
  });
}
