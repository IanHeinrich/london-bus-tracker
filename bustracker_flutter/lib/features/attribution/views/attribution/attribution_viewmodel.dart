import 'package:stacked/stacked.dart';
import 'package:url_launcher/url_launcher.dart';

/// The credits the data and map licences ask for. Each link opens in the
/// browser.
class AttributionViewModel extends BaseViewModel {
  static const oglLink =
      'https://www.nationalarchives.gov.uk/doc/open-government-licence/version/3/';

  /// Credit lines, each with the page it points to where there is one.
  static const credits = <({String text, String? link})>[
    (
      text:
          'Contains public sector information licensed under the Open '
          'Government Licence v3.0.',
      link: oglLink,
    ),
    (text: 'Powered by TfL Open Data', link: null),
    (text: 'Traffic camera images: TfL JamCams', link: null),
    (
      text: 'Contains OS data © Crown copyright and database rights',
      link: null,
    ),
    (text: 'Geomni UK Map data © and database rights', link: null),
    (
      text: '© OpenStreetMap contributors (ODbL)',
      link: 'https://www.openstreetmap.org/copyright',
    ),
    (text: 'OpenMapTiles', link: 'https://openmaptiles.org'),
  ];

  static const disclaimer =
      'Not affiliated with Transport for London. Times are estimates.';

  /// Opens [link] in an app outside this one, the browser for a web page.
  Future<void> openLink(String link) async {
    try {
      await launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication);
    } on Object {
      // Nothing can open it; the address stays on screen to read.
    }
  }
}
