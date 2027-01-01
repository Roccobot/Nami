#!/usr/bin/env python3
"""Build the page where the owner revises every interface text of Nami.

Usage: scripts/texts-build.py <output.html>

Reads all the string catalogs and the texts of the modules (Convert, Edit/Annotate), joins the texts that are
identical in both languages, says where each one appears (menu path, settings pane or part of the
app), groups the places into modules and writes scripts/texts-page.html.in with that data inside.
The page is published as a private artifact and keeps the revisions in its own store;
scripts/texts-apply.py brings them back into the catalogs.
"""
import collections
import hashlib
import json
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
APP = ROOT / 'FlowVision'
STORYBOARD = APP / 'Resources/Base.lproj/Main.storyboard'
CATALOGS = {
    'Localizable': APP / 'Resources/Localizable.xcstrings',
    'InfoPlist': APP / 'Resources/InfoPlist.xcstrings',
    'Main': APP / 'Resources/mul.lproj/Main.xcstrings',
    'ServicesMenu': APP / 'Resources/ServicesMenu.xcstrings',
    **{name: APP / f'Sources/SettingsViews/mul.lproj/{name}SettingsViewController.xcstrings'
       for name in ('General', 'Actions', 'Tagging', 'Custom', 'Advanced', 'Demo')},
    'VideoPreview': ROOT / 'QuickLookVideo/Preview/Localizable.xcstrings',
    'VideoPreviewName': ROOT / 'QuickLookVideo/Preview/InfoPlist.xcstrings',
    'VideoThumbnailName': ROOT / 'QuickLookVideo/Thumbnail/InfoPlist.xcstrings',
}
PANES = {'General': 'Generali', 'Actions': 'Funzionalità', 'Tagging': 'Etichette', 'Custom': 'Visualizzatore',
         'Advanced': 'Avanzate', 'Demo': 'Demo', 'About': 'Info', 'Converter': 'Conversione file'}
GUIDE = 'Funzionalità di Nami'
# The rows that SettingsLayout.swift takes to another pane, by the pane of their xib and the
# identifier of the text, and the texts of the xibs that the panes no longer show.
MOVED = {
    ('Custom', 'EBi-bb-P2R'): 'Generali', ('Custom', '5e8-7g-fZU'): 'Generali', ('Custom', 'j7K-4t-OSf'): 'Generali',
    ('Custom', 'Bue-hM-I6g'): 'Generali', ('Custom', 'Jbl-Lw-mRw'): 'Generali',
    ('Custom', 'AIL-Oh-a8t'): 'Funzionalità', ('Custom', 'Mne-y2-Qd1'): 'Funzionalità',
    ('Custom', '7aF-tg-6Qj'): 'Avanzate', ('Custom', 'Z13-dJ-JBv'): 'Avanzate', ('Custom', '6Lz-fa-9PG'): 'Avanzate',
    ('Custom', 'yBn-Nt-UPF'): 'Avanzate', ('Custom', 'Apw-rY-geq'): 'Avanzate', ('Custom', '7DQ-m2-6si'): 'Avanzate',
    ('General', 'x5i-CI-gSv'): 'Avanzate', ('General', '7aF-tg-6Qj'): 'Avanzate', ('General', 'Z13-dJ-JBv'): 'Avanzate',
    ('General', 'Uce-9P-gQt'): 'Funzionalità',
    ('Tagging', 'Elm-3Y-yxv'): 'Funzionalità', ('Tagging', 'tRG-X6-q84'): 'Funzionalità', ('Tagging', '6PU-he-9gg'): 'Funzionalità',
    ('Actions', 'VtW-9m-Sj8'): GUIDE, ('Actions', 'xau-nf-fbD'): GUIDE, ('Actions', 'jjU-gf-0lm'): GUIDE,
    ('Actions', 'qK4-Oc-vMt'): GUIDE, ('Actions', 'Ple-dV-Ujq'): GUIDE, ('Actions', 'kUa-1f-s4l'): GUIDE,
    ('Actions', 'xwz-xM-bF8'): GUIDE, ('Actions', 'bjd-tP-l6n'): GUIDE, ('Actions', 'diV-0n-cUs'): GUIDE,
    ('Actions', 'p6V-rJ-gwR'): GUIDE,
}
UNSEEN = {('Custom', 'LhC-eA-T51'), ('Custom', 'Qaf-Kv-J4c'), ('Custom', 'pgf-uX-6Yv'), ('Custom', 'QHt-c1-9Ji'),
          ('General', 'EBi-bb-P2R'), ('General', 'qe3-7u-Trn'), ('General', 'QqU-Xz-7dB'), ('Tagging', 'R7m-7o-ENQ')}
# Part of the app where the texts of a source file appear: first match wins.
FINDER = 'Anteprima dal Finder'
VIDEOS = 'Video nel Finder'
# The Debug app has a service of its own, which the released app never shows.
DEBUG_ONLY = {('ServicesMenu', 'Preview in NamiDbg')}
PARTS = [
    (r'^(?:NameMangler|Rename|MouseScroll|TrackpadPan)', 'Impostazioni › Funzionalità'),
    (r'^(?:WindowOptions|AppTheme)', 'Impostazioni › Generali'),
    (r'^(?:BackgroundOptions|ViewerOptions)', 'Impostazioni › Visualizzatore'),
    (r'^(?:UserName|SettingsTransfer|ThumbStore)', 'Impostazioni › Avanzate'),
    (r'^WindowController', 'Barra degli strumenti'),
    (r'^(?:Scandaglio|FileInfoWindow)', 'Informazioni sul file'),
    (r'^ImageProcess', 'Dati EXIF e dei video'),
    (r'^(?:ImageStatusBar|FootBar|PanelBar|PanelStrip|PathLine)', 'Barra in basso'),
    (r'^(?:LargeImage|VideoP|AutoScroll|RightMouse)', 'Immagine grande'),
    (r'^ImageEditing', "Annotazioni sull'immagine"),
    (r'^FinderPreview', FINDER),
    (r'^(?:FileOperation|ExternalOpen)', 'Operazioni sui file'),
    (r'^CustomCollection', 'Griglia delle miniature'),
    (r'^(?:CustomOutline|Favorites)', 'Cartelle e preferiti'),
    (r'^(?:CustomProfile|LayoutProfile)', 'Profili e aspetto'),
    (r'^(?:FileSystem|Search)', 'Ricerca, filtri e ordinamento'),
    (r'^(?:Tagging|FinderTag)', 'Tag'),
    (r'^(?:SplitPane|PaneContainer|WindowManagement)', 'Finestre e pannelli'),
]
OTHER = 'Avvisi e altri testi'
# The modules keep their texts in one file each: the package and the section of that file for each
# table, then where the texts of a key appear (area, detail): first match wins.
PACKAGES = ROOT / 'Packages'
MODULE_TABLES = {'Convert': ('NamiConvert', 'ui'), 'ConvertEngine': ('NamiConvert', 'core'), 'Annotate': ('NamiAnnotate', 'ui')}
CONVERT = 'Conversione file'
GENERAL = r'(?:autoOrient|flatten|keepAnimation|keepDates|keepEXIF|keepIPTC|keepXMP|profile|removeGPS|section\.metadata|section\.options)'
NAMES = r'(?:case|counterStart|example|pattern|patternHelp|section\.name)'
PLACE = r'(?:choose|conflict|destination|folder|keepStructure|section\.destination|subfolderName)'
CONVERT_PARTS = [
    (r'^(?:tab|window|bar|preview|settings|zoom|info)\.', f'{CONVERT} › Finestra', ''),
    (r'^(?:input|status|scope)\.', f'{CONVERT} › Origine e Destinazione', ''),
    (r'^profiles\.', f'{CONVERT} › Profili', ''),
    (rf'^output\.{GENERAL}$|^profile\.', f'{CONVERT} › Impostazioni generali', ''),
    (rf'^output\.{PLACE}$|^destination\.|^conflict\.(?:rename|ask|skip|replace)$', f'{CONVERT} › Parametri', 'Destinazione'),
    (rf'^output\.{NAMES}$|^(?:case|token)\.', f'{CONVERT} › Parametri', 'Nomi dei file'),
    (r'^(?:output|format|tiff|chroma|depth|pngFilter|webpPreset|x265Preset|x265Tune)\.', f'{CONVERT} › Parametri', 'Formato'),
    (r'^(?:resize\.|panel\.resize)', f'{CONVERT} › Ridimensiona', ''),
    (r'^(?:watermark\.|panel\.watermark)', f'{CONVERT} › Filigrana', ''),
    (r'^(?:actions\.|panel\.actions)', f'{CONVERT} › Moduli', ''),
    (r'^group\.', f'{CONVERT} › Moduli', 'Categorie'),
    (r'^action\.', f'{CONVERT} › Moduli', 'Nomi dei moduli'),
    (r'^(?:param|font|number)\.', f'{CONVERT} › Moduli', 'Valori'),
    (r'^choice\.', f'{CONVERT} › Moduli', 'Scelte'),
]
CONVERT_ALERTS = (f'{CONVERT} › Domande e avvisi', '')
CONVERT_ERRORS = (f'{CONVERT} › Errori', '')
ANNOTATE = 'Modifica/Annota'
ANNOTATE_PARTS = [
    (r'^tool\.', f'{ANNOTATE} › Strumenti', ''),
    (r'^(?:undo|redo|zoom|value)\.|^note\.', f'{ANNOTATE} › Finestra', ''),
    (r'^save\.|^copy\.', f'{ANNOTATE} › Salvataggio', ''),
    (r'^(?:params?|color|faces|slider|words|pick|image)\.', f'{ANNOTATE} › Parametri', ''),
    (r'^style\.', f'{ANNOTATE} › Parametri', 'Stili salvati'),
    (r'^(?:module|choice)\.', f'{ANNOTATE} › Regola', ''),
    (r'^align\.', f'{ANNOTATE} › Elementi', 'Allineamenti'),
    (r'^(?:marks?|kind)\.', f'{ANNOTATE} › Elementi', 'Elenco'),
    (r'^menu\.', f'{ANNOTATE} › Elementi', 'Menu'),
]
ANNOTATE_ALERTS = (f'{ANNOTATE} › Domande e avvisi', '')
# The modules of the page, in its order, each with the areas it takes: first match wins. The short
# name of an area inside its module is what follows the prefix in the second pattern.
MODULES = [
    ('Menu', r'^(?:Menu |Barra dei menu$)', r'^Menu '),
    ('Finestra principale', r'^(?:Barra degli strumenti|Barra in basso|Griglia|Cartelle|Ricerca|Finestre e pannelli|Tag$|Profili e aspetto)', None),
    ('Immagine e file', rf"^(?:Immagine grande|Annotazioni|Informazioni sul file|Dati EXIF|Operazioni sui file|{FINDER}$|{VIDEOS}$)", None),
    ('Impostazioni', r'^Impostazioni › ', r'^Impostazioni › '),
    (CONVERT, rf'^{CONVERT} › ', rf'^{CONVERT} › '),
    (ANNOTATE, rf'^{ANNOTATE} › ', rf'^{ANNOTATE} › '),
    ('Avvisi e richieste', r'', None),
]


def module_of(area):
    """The module of an area and the name of the area inside it."""
    for name, pattern, prefix in MODULES:
        if re.search(pattern, area):
            return name, re.sub(prefix, '', area) if prefix else area
    raise ValueError(area)


def text_of(entry, lang):
    unit = entry.get('localizations', {}).get(lang, {}).get('stringUnit')
    return unit['value'] if unit else None


def module_texts(package):
    """The file with the texts of a module."""
    return PACKAGES / package / 'Tools/strings.json'


def module_catalogs():
    """The texts of the modules, one table per section, in the shape of a string catalog."""
    return {table: {key: {'localizations': {lang: {'stringUnit': {'value': text[lang]}} for lang in ('en', 'it')}}
                    for key, text in json.loads(module_texts(package).read_text(encoding='utf-8'))[section].items()}
            for table, (package, section) in MODULE_TABLES.items()}


def menu_paths():
    """ObjectID -> titles of the menus above it, from the storyboard; None for what never appears.

    Never appearing means hidden in the storyboard, itself or a menu above it, with no outlet that
    could show it at run time.
    """
    root = ET.parse(STORYBOARD).getroot()
    parent = {child: node for node in root.iter() for child in node}
    outlets = {outlet.get('destination') for outlet in root.iter('outlet')}
    paths = {}
    for node in root.iter():
        if not node.get('id'):
            continue
        path, above = [], node
        never = node.get('hidden') == 'YES' and node.get('id') not in outlets
        while above in parent:
            above = parent[above]
            if above.tag == 'menuItem' and above.get('title'):
                path.append(above.get('title'))
                never = never or (above.get('hidden') == 'YES' and above.get('id') not in outlets)
        paths[node.get('id')] = None if never else path[::-1]
    return paths


def main():
    out = Path(sys.argv[1])
    catalogs = {name: json.loads(path.read_text())['strings'] for name, path in CATALOGS.items() if path.exists()}
    # After the catalogs of the app: a text the module shares with the app keeps the identifier it had.
    catalogs.update(module_catalogs())
    sources = {p.name: p.read_text() for p in sorted((APP / 'Sources').rglob('*.swift'))}
    italian_menu = {text_of(v, 'en'): text_of(v, 'it') for v in catalogs['Main'].values()}
    paths = menu_paths()

    def place(table, key):
        if table == 'ConvertEngine':
            return CONVERT_ERRORS
        if table == 'Convert':
            return next(((area, detail) for pattern, area, detail in CONVERT_PARTS if re.match(pattern, key)), CONVERT_ALERTS)
        if table == 'Annotate':
            return next(((area, detail) for pattern, area, detail in ANNOTATE_PARTS if re.match(pattern, key)), ANNOTATE_ALERTS)
        if table == 'InfoPlist':
            return 'Richieste di macOS', ''
        if table == 'ServicesMenu':
            return FINDER, ''
        if table.startswith('Video'):
            return VIDEOS, '' if table == 'VideoPreview' else 'Nomi in Impostazioni di Sistema'
        if table == 'Main':
            path = [italian_menu.get(t, t) for t in paths.get(key.split('.')[0], [])]
            if not path:
                return 'Barra dei menu', ''
            return f'Menu {path[0]}', ' › '.join(path[1:])
        if table in PANES:
            return f"Impostazioni › {MOVED.get((table, key.split('.')[0]), PANES[table])}", ''
        literal = json.dumps(key, ensure_ascii=False)
        if '"' not in key and re.search(rf'NSLocalizedString\({re.escape(literal)}, comment: "[^"]*(?:Settings|settings)', sources['SettingsLayout.swift']):
            comment = re.search(rf'NSLocalizedString\({re.escape(literal)}, comment: "([^"]*)"', sources['SettingsLayout.swift'])[1]
            named = {'General': 'Generali', 'Viewer': 'Visualizzatore', 'Features': 'Funzionalità', 'Advanced': 'Avanzate'}
            other = GUIDE if "Nami's features" in comment else 'Etichette' if 'ags' in comment else 'Avanzate'
            return f'Impostazioni › {named.get(comment.split()[0], other)}', ''
        for name, text in sources.items():
            if literal in text:
                pane = re.match(r'(\w+)SettingsViewController', name)
                if pane:
                    return f'Impostazioni › {PANES.get(pane[1], pane[1])}', ''
                return next((part for pattern, part in PARTS if re.match(pattern, name)), OTHER), ''
        return OTHER, ''

    groups, hidden = collections.OrderedDict(), []
    for table, strings in catalogs.items():
        for key in sorted(strings):
            english, italian = text_of(strings[key], 'en'), text_of(strings[key], 'it')
            if not english or not italian or not re.search(r'[^\W\d_]', english + italian) or (table, key) in DEBUG_ONLY \
                    or (table, key.split('.')[0]) in UNSEEN:
                continue
            if table == 'Main' and paths.get(key.split('.')[0], []) is None:
                hidden.append(english)
                continue
            group = groups.setdefault((english, italian), {'en': english, 'it': italian, 'keys': [], 'places': []})
            group['keys'].append(f'{table}|{key}')
            where = place(table, key)
            if where not in group['places']:
                group['places'].append(where)
    areas = collections.defaultdict(list)
    for group in groups.values():
        group['id'] = hashlib.sha1(group['keys'][0].encode()).hexdigest()[:16]
        area, detail = group['places'][0]
        others = sorted({a + (f' › {d}' if d else '') for a, d in group.pop('places')[1:]})
        group['where'] = detail
        group['also'] = others
        areas[area].append(group)

    modules = [name for name, _, _ in MODULES]
    inner = [area for _, area, _ in CONVERT_PARTS] + [CONVERT_ALERTS[0], CONVERT_ERRORS[0]] \
        + [area for _, area, _ in ANNOTATE_PARTS] + [ANNOTATE_ALERTS[0]]

    def order(area):
        rank = ('Menu', 'Barra dei menu', 'Barra', 'Griglia', 'Cartelle', 'Ricerca', 'Immagine', 'Annotazioni',
                'Informazioni', 'Operazioni', 'Impostazioni')
        inside = inner.index(area) if area in inner else next((i for i, r in enumerate(rank) if area.startswith(r)), len(rank))
        return (modules.index(module_of(area)[0]), inside, area)

    data = {
        'version': re.search(r'MARKETING_VERSION = ([\d.]+)', (ROOT / 'FlowVision.xcodeproj/project.pbxproj').read_text())[1],
        'areas': [{'name': a, 'module': module_of(a)[0], 'label': module_of(a)[1],
                   'items': sorted(areas[a], key=lambda g: (g['where'], g['it'].lower()))}
                  for a in sorted(areas, key=order)],
    }
    page = (ROOT / 'scripts/texts-page.html.in').read_text()
    blob = json.dumps(data, ensure_ascii=False, separators=(',', ':')).replace('<', '\\u003c')
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(page.replace('__DATA__', blob))
    print(f"{sum(len(a['items']) for a in data['areas'])} texts, {sum(len(g['keys']) for g in groups.values())} keys, "
          f"{len(hidden)} left out because their menus never appear")
    for area in data['areas']:
        print(f"{len(area['items']):5}  {area['module']:20} {area['label']}")


if __name__ == '__main__':
    main()
