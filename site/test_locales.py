"""Static locale publication checks; run with python3 site/test_locales.py."""
import json
import re
import sys
import tempfile
import unittest
from unittest.mock import patch
from pathlib import Path
import zipfile
from urllib.parse import parse_qs, unquote, urlsplit
import xml.etree.ElementTree as ET

from bs4 import BeautifulSoup

from build_locales import BASE, SITE, LOCALES, build, locale_url
from publish import FILES
import windows_download


class LocalePublicationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.pages = {lang: BeautifulSoup((SITE / name).read_text(encoding="utf-8"), "html.parser")
                     for lang, name in [(lang, config["file"]) for lang, config in LOCALES.items()]}

    def test_generated_pages_are_current(self):
        for name, content in build().items():
            self.assertEqual((SITE / name).read_text(encoding="utf-8"), content, name)

    def test_locales_have_reciprocal_routes_and_consistent_metadata(self):
        routes = {lang: locale_url(lang) for lang in LOCALES}
        for lang, page in self.pages.items():
            with self.subTest(lang=lang):
                self.assertEqual(page.html["lang"], lang)
                self.assertEqual(page.html["dir"], LOCALES[lang].get("dir", "ltr"))
                self.assertEqual(page.select_one('link[rel="canonical"]')["href"], routes[lang])
                self.assertEqual(page.select_one('meta[property="og:url"]')["content"], routes[lang])
                self.assertEqual({t["hreflang"]: t["href"] for t in page.select('link[hreflang]')},
                                 {**routes, "x-default": BASE})
                self.assertNotIn("noindex", page.select_one('meta[name="robots"]')["content"])
                schema = json.loads(page.select_one('#software-schema').string)
                self.assertEqual(schema["url"], routes[lang])
                self.assertEqual(schema["downloadUrl"], routes[lang] + "#download")
                for selector in ['meta[property="og:title"]', 'meta[name="twitter:title"]']:
                    self.assertEqual(page.select_one(selector)["content"], page.title.string)
                for selector in ['meta[name="description"]', 'meta[property="og:description"]', 'meta[name="twitter:description"]']:
                    self.assertEqual(page.select_one(selector)["content"], schema["description"])
                self.assertEqual({a['hreflang'] for a in page.select('.language-options a[href]')}, set(LOCALES))
                self.assertEqual(page.select_one('.language-options [aria-current=page]')['hreflang'], lang)
                self.assertTrue(all(a.get('dir') == 'auto' for a in page.select('[data-locale]')))
                self.assertEqual(page.select_one('#spin-angle').get('dir'), 'ltr')
                self.assertEqual(page.select_one('#aircraft-power').get('dir'), 'ltr')
                runtime = json.loads(page.select_one('#locale-data').string)
                self.assertEqual(set(runtime['aircraft']), {'jet', 'stik', 'extra', 'mustang', 'timber', 'heli'})
                self.assertTrue(all(runtime['ui'].values()))
                self.assertEqual(len(page.select('h1')), 1)
        root = ET.parse(SITE / "sitemap.xml").getroot()
        self.assertEqual({tag.text for tag in root.findall('{*}url/{*}loc')}, set(routes.values()))

    def test_no_script_content_and_downloads_remain_available(self):
        downloads = []
        for lang, page in self.pages.items():
            with self.subTest(lang=lang):
                self.assertTrue(page.select_one('.download-help [data-i18n="macInstall"]')["href"]
                                .endswith("/docs/FIRST-LAUNCH.md#install-on-macos"))
                self.assertEqual(len(page.select("#mac-steps li")), 3)
                self.assertIn("OpenRC Simulator.app", page.select_one("#mac-steps").get_text())
                self.assertEqual(page.select_one("#mac-steps a")["href"], "https://support.apple.com/102445")
                downloads.append({a["href"] for a in page.select('a[href]')
                                  if '/releases/download/' in a["href"]})
                for tag in page.select('[data-i18n]'):
                    self.assertTrue(tag.get_text(strip=True), tag["data-i18n"])
                self.assertEqual(len(page.select('.faq-list article')), 5)
                self.assertFalse(page.select('.faq details, .faq [hidden]'))
        self.assertTrue(downloads[0])
        for links in downloads[1:]:
            self.assertEqual(downloads[0], links)

    def test_windows_setup_promotes_verified_release_and_preserves_portable(self):
        tag = self.pages['en'].select_one('.release-tag').get_text().split()[0]
        zip_name = f'openrc-simulator-{tag}-windows-x86_64.zip'
        commit, run_id = '1' * 40, '12345'
        with tempfile.TemporaryDirectory() as tmp:
            directory = Path(tmp)
            with zipfile.ZipFile(directory / zip_name, 'w') as archive:
                archive.writestr('game', b'game')
            with patch.object(sys, 'path', [str(SITE.parent), *sys.path]), \
                    patch('tools.release.manifest.verify') as verify:
                verify.return_value = {
                    'format': 'openrc-release-manifest-v3',
                    'artifacts': [{}, {'filename': zip_name, 'bytes': 1371300000}, {}],
                    'installers': [{'bytes': 1200000001}],
                }
                release = (directory, tag, commit, run_id)
                outputs = build(release=release)
                verify.assert_called_once_with(directory, expected_tag=tag, expected_commit=commit,
                                               expected_run_id=run_id, expected_repository=windows_download.REPOSITORY)
                verify.return_value = {'format': 'openrc-release-manifest-v2'}
                self.assertIsNone(windows_download.read_release(*release))
                verify.side_effect = ValueError("digest mismatch")
                with self.assertRaisesRegex(ValueError, 'digest mismatch'):
                    windows_download.read_release(*release)

        record = json.loads(outputs[windows_download.RECORD.name])
        translations = json.loads((SITE / "locales/windows.json").read_text(encoding="utf-8"))
        self.assertEqual(record['payload_bytes'], 4)
        for lang, config in LOCALES.items():
            with self.subTest(lang=lang):
                page = BeautifulSoup(outputs[config["file"]], "html.parser")
                cards = page.select('.download-links a')
                self.assertEqual(len(cards), 4)
                setup, portable = cards[:2]
                self.assertTrue(portable['href'].endswith('/' + zip_name))
                self.assertEqual(setup['href'], portable['href'][:-4] + '-setup.exe')
                self.assertIn('1\u202f201 MB', setup.get_text())
                self.assertIn('1\u202f372 MB', portable.get_text())
                self.assertEqual(setup.select_one('.windows-edition').string, translations[lang]['setup'])
                self.assertEqual(portable.select_one('.windows-edition').string, translations[lang]['portable'])
                help_link = page.select_one('.download-intro[data-setup] a')
                self.assertIn('/' + tag + '/docs/FIRST-LAUNCH.md#1-download-and-check', help_link['href'])
                original = str(page.select_one('#download'))
                windows_download.render(page, record, translations[lang])
                self.assertEqual(str(page.select_one('#download')), original)
                windows_download.render(page, None, translations[lang])
                self.assertFalse(page.select('[data-setup], .windows-edition, .download-intro[hidden]'))
                self.assertEqual(len(page.select('.download-links a')), 3)
                with self.assertRaisesRegex(ValueError, 'must match'):
                    windows_download.render(page, {**record, 'tag': 'v9.9.9'}, translations[lang])

    def test_fpv_and_blimp_guides_are_reachable_from_the_hero_and_readme(self):
        readme = (SITE.parent / 'README.md').read_text(encoding='utf-8')
        self.assertIn('](#fpv-racing-and-rc-blimp)', readme)
        for lang, page in self.pages.items():
            with self.subTest(lang=lang):
                self.assertIsNotNone(page.select_one('.hero-copy a[href="#fpv-blimp"]'))
                for vehicle in ('ion-r5', 'rc-blimp'):
                    card = page.select_one(f'#fpv-blimp #{vehicle}')
                    self.assertIsNotNone(card)
                    self.assertTrue(card.h3.get_text(strip=True))
                    self.assertTrue(card.p.get_text(strip=True))
                    self.assertTrue(card.img['alt'])
                    self.assertEqual(card.img['src'], f'assets/{vehicle}-studio.webp')
                    self.assertIn('site/' + card.img['src'], readme)

    def test_donation_links_and_funding_goal_are_available_in_every_language(self):
        paypal = 'https://www.paypal.com/paypalme/bultodepapas'
        steam_fee = 'https://partner.steamgames.com/doc/gettingstarted/appfee'
        for lang, page in self.pages.items():
            with self.subTest(lang=lang):
                self.assertEqual(page.select_one('.hero-donate')['href'], paypal)
                self.assertEqual(page.select_one('.donation-button')['href'], paypal)
                self.assertEqual(page.select_one('[data-i18n="donateGoal"] a')['href'], steam_fee)
                for key in ('donateHero', 'donateHeading', 'donateGoal', 'donateWhy', 'donateRoadmap', 'donateCta'):
                    self.assertTrue(page.select_one(f'[data-i18n="{key}"]').get_text(strip=True))

    def test_clearview_guide_is_visible_and_its_markdown_is_publishable(self):
        for lang, page in self.pages.items():
            with self.subTest(lang=lang):
                guide = page.select_one('#clearview')
                self.assertIsNotNone(guide)
                self.assertFalse(guide.select('[hidden], details'))
                self.assertEqual(len(guide.select('.clearview-steps li')), 3)
                self.assertIsNotNone(page.select_one('.download-help a[href="#clearview"]'))
                self.assertEqual([a['href'] for a in guide.select('.clearview-sources a')], [
                    'https://rcflightsim.com/models.html',
                    'https://gunnerson.homestead.com/files/clearview_models.htm',
                ])
                route = guide.select_one('[data-i18n="clearviewMarkdown"]')['href']
                self.assertIn(route, FILES)
                markdown = (SITE / route).read_text(encoding='utf-8')
                self.assertEqual(len(re.findall(r'^\d\. ', markdown, re.M)), 3)
                for filename in ('.zip', 'params.txt', '.ac', '.lst'):
                    self.assertIn(f'`{filename}`', markdown)
                self.assertIn('64 MiB', markdown)
                # v0.3.0 is the first release with ClearView test flight and saving.
                self.assertIn('v0.3.0', markdown)
                self.assertNotIn('v0.2.7', markdown)
                for format_name in ('PNG', 'JPEG', 'GIF', 'BMP'):
                    self.assertIn(format_name, markdown)
                self.assertNotIn('<strong>', markdown)
                self.assertNotIn('<code>', markdown)
                translations = re.findall(r'\]\((clearview-import-[^)]+\.md)\)', markdown)
                self.assertEqual(len(set(translations)), len(LOCALES))
                for translation in translations:
                    self.assertTrue((SITE / translation).is_file())

    def test_assets_and_internal_links_resolve_in_project_subdirectory(self):
        for lang, page in self.pages.items():
            with self.subTest(lang=lang):
                ids = [tag["id"] for tag in page.select('[id]')]
                self.assertEqual(len(ids), len(set(ids)))
                for tag in page.select('[src], [href], [data-src]'):
                    for attribute in ("src", "href", "data-src"):
                        if attribute not in tag.attrs:
                            continue
                        url = urlsplit(tag[attribute])
                        if url.scheme or url.netloc:
                            continue
                        self.assertFalse(url.path.startswith('/'), tag[attribute])
                        if url.path:
                            target = SITE / unquote(url.path)
                            self.assertTrue(target.exists(), tag[attribute])
                        elif url.fragment:
                            self.assertIn(unquote(url.fragment), ids)

    def test_readme_downloads_route_to_the_published_release(self):
        readme = (SITE.parent / 'README.md').read_text(encoding='utf-8')
        routes = re.findall(r'\[Download ZIP\]\(([^)]+)\)', readme)
        self.assertEqual(len(routes), 3)
        platforms = set()
        for route in routes:
            url = urlsplit(route)
            self.assertEqual(url.scheme + '://' + url.netloc + url.path,
                             BASE + 'en.html')
            self.assertEqual(url.fragment, 'download')
            query = parse_qs(url.query)
            platform, release = query['download'][0], query['release'][0]
            platforms.add(platform)
            self.assertEqual(query['utm_source'], ['github'])
            self.assertEqual(query['utm_campaign'], ['readme'])
            for page in self.pages.values():
                version = release.removeprefix('v')
                self.assertEqual(json.loads(page.select_one('#software-schema').string)['softwareVersion'], version)
                self.assertEqual(page.select_one('.hero-top .release-stage').get_text(strip=True).split('/')[-1].strip(), version)
                self.assertEqual(len(page.select('script[src^="downloads.js?"]')), 1)
                targets = [a['href'] for a in page.select('#download a[href]')
                           if '/releases/download/' + release + '/' in a['href']
                           and '-' + platform + '-' in a['href'] and a['href'].endswith('.zip')]
                self.assertEqual(len(targets), 1)
        self.assertEqual(platforms, {'windows', 'linux', 'macos'})


if __name__ == "__main__":
    unittest.main()
