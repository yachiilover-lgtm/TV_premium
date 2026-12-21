import 'package:flutter_test/flutter_test.dart';
import 'package:tv_premium/services/archive_catalog_service.dart';

void main() {
  group('ArchiveCatalogService.verifiedLicence', () {
    test('accepts CC BY and CC BY-SA', () {
      expect(ArchiveCatalogService.verifiedLicence({
        'licenseurl': 'https://creativecommons.org/licenses/by/4.0/'
      })?.label, 'Creative Commons Attribution');
      expect(ArchiveCatalogService.verifiedLicence({
        'licenseurl': 'https://creativecommons.org/licenses/by-sa/4.0/'
      })?.label, 'Creative Commons Attribution-ShareAlike');
    });

    test('does not trust free-form rights text as licence proof', () {
      expect(ArchiveCatalogService.verifiedLicence({
        'rights': 'This film is in the public domain'
      }), isNull);
      expect(ArchiveCatalogService.verifiedLicence({
        'licenseurl': 'https://creativecommons.org/publicdomain/mark/1.0/'
      })?.label, 'Public Domain');
    });

    test('rejects unknown, NC, and ND licences', () {
      expect(ArchiveCatalogService.verifiedLicence({'rights': 'All rights reserved'}), isNull);
      expect(ArchiveCatalogService.verifiedLicence({
        'licenseurl': 'https://creativecommons.org/licenses/by-nc/4.0/'
      }), isNull);
      expect(ArchiveCatalogService.verifiedLicence({
        'licenseurl': 'https://creativecommons.org/licenses/by-nd/4.0/'
      }), isNull);
    });
  });
}
