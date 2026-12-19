"""Fetches the contents of well-known homeopathic combination products from
openFDA and writes tool/combinations_fda.json. Each current listing (one
NDC product code) brings two independent records of what is in it:

- the NDC directory's structured list: each substance and one strength,
  typed in by the maker. It allows one strength per substance, so a remedy
  at two potencies loses one (Valeriana 6X and 15X), and it has typing
  errors (3M for 3X).
- the label's Active ingredients text, as printed on the bottle.

tool/known_combinations.dart reads both and writes a formula only where
they agree, taking the potencies from the label.

Run from the repository root:   python tool/fetch_combinations.py
Then:                           dart run tool/known_combinations.dart

The second step maps the FDA's substance names to Aurum's remedy names and
writes lib/domain/known_combinations.dart. Products a maker no longer lists,
or lists with fewer than two ingredients, are skipped and reported.

Every Newton Homeopathics combination is fetched by labeler: NEWTON.
"""
import json, re, time, urllib.error, urllib.parse, urllib.request
import xml.etree.ElementTree as ET

# (brand as the FDA lists it, maker as Aurum names it, labeler must contain)
PRODUCTS = [
    ('Coldcalm', 'Boiron', 'boiron'),
    ('Chestal Cold and Cough', 'Boiron', 'boiron'),
    ('Chestal Kids Cold and Cough', 'Boiron', 'boiron'),
    ('Camilia', 'Boiron', 'boiron'),
    ('SinusCalm', 'Boiron', 'boiron'),
    ('AllergyCalm', 'Boiron', 'boiron'),
    ('SleepCalm', 'Boiron', 'boiron'),
    ('StressCalm', 'Boiron', 'boiron'),
    ('ThroatCalm', 'Boiron', 'boiron'),
    ('VoiceCalm', 'Boiron', 'boiron'),
    ('GasCalm', 'Boiron', 'boiron'),
    ('AcidCalm', 'Boiron', 'boiron'),
    ('NauseaCalm', 'Boiron', 'boiron'),
    ('MotionCalm', 'Boiron', 'boiron'),
    ('DiarrheaCalm', 'Boiron', 'boiron'),
    ('HemCalm', 'Boiron', 'boiron'),
    ('WartCalm', 'Boiron', 'boiron'),
    ('Arnicare Leg Cramps', 'Boiron', 'boiron'),
    ('Arnicare Arthritis', 'Boiron', 'boiron'),
    ('Cyclease Cramps', 'Boiron', 'boiron'),
    ('Cyclease Menopause', 'Boiron', 'boiron'),
    ('Cyclease PMS', 'Boiron', 'boiron'),
    ('Jet Lag Relief', 'Boiron', 'boiron'),
    ('Gasalia', 'Boiron', 'boiron'),
    ('Acidil', 'Boiron', 'boiron'),
    ('ColicComfort', 'Boiron', 'boiron'),
    ('Leg Cramps', "Hyland's", 'hyland'),
    ('Leg Cramps PM', "Hyland's", 'hyland'),
    ('Calms Forte', "Hyland's", 'hyland'),
    ('Restful Legs', "Hyland's", 'hyland'),
    ('Restful Legs PM', "Hyland's", 'hyland'),
    ('Bioplasma', "Hyland's", 'hyland'),
    ('Nerve Tonic', "Hyland's", 'hyland'),
    ('Backache Relief', "Hyland's", 'hyland'),
    ('Seasonal Allergy Relief', "Hyland's", 'hyland'),
    ('Defend Cold and Mucus', "Hyland's", 'hyland'),
    ('Cold and Cough 4 Kids', "Hyland's", 'hyland'),
    ('Sniffles N Sneezes 4 Kids', "Hyland's", 'hyland'),
    ('Baby Oral Pain Relief', "Hyland's", 'hyland'),
    ('Hylands Naturals Earache Drops', "Hyland's", 'hyland'),
    ('Tiny Cold', "Hyland's", 'hyland'),
    ('Earache Relief', 'Similasan', 'similasan'),
    ('Ear Wax Relief', 'Similasan', 'similasan'),
    ('Ear Ringing Remedy', 'Similasan', 'similasan'),
    ('Traumeel', 'Heel', 'heel'),
    ('Zeel', 'Heel', 'heel'),
    ('T-Relief', 'MediNatura', 'medinatura'),
]


# Every combination Newton Laboratories lists: (labeler as the FDA lists
# it, maker as Aurum names it).
NEWTON = ('Newton Laboratories', 'Newton Homeopathics')


def get(path, search, limit=100, skip=0):
    query = urllib.parse.quote(search)
    url = f'https://api.fda.gov/drug/{path}.json?search={query}&limit={limit}&skip={skip}'
    for attempt in range(4):
        try:
            with urllib.request.urlopen(url, timeout=60) as response:
                time.sleep(0.3)
                return json.load(response).get('results', [])
        except urllib.error.HTTPError as error:
            if error.code == 404:
                return []
            if error.code != 429 or attempt == 3:
                raise
            time.sleep(5)
    return []


def label_text(ndc):
    """The label's Active ingredients text for product [ndc], from openFDA
    or, where openFDA has none, DailyMed (the same labels, as filed)."""
    for record in get('label', f'openfda.product_ndc:"{ndc}"', limit=5):
        text = ' '.join(record.get('active_ingredient', []))
        if text.strip():
            return re.sub(r'\s+', ' ', text).strip()
    return dailymed_text(ndc)


# The label section DailyMed files the Active ingredients under (LOINC).
ACTIVE_SECTION = '55106-9'


def dailymed_text(ndc):
    url = f'https://dailymed.nlm.nih.gov/dailymed/services/v2/spls.json?ndc={ndc}'
    try:
        with urllib.request.urlopen(url, timeout=60) as response:
            spls = json.load(response).get('data', [])
        time.sleep(0.3)
        if not spls:
            return None
        url = f"https://dailymed.nlm.nih.gov/dailymed/services/v2/spls/{spls[0]['setid']}.xml"
        with urllib.request.urlopen(url, timeout=60) as response:
            root = ET.fromstring(response.read())
        time.sleep(0.3)
    except (urllib.error.URLError, ET.ParseError, KeyError):
        return None
    ns = {'v3': 'urn:hl7-org:v3'}
    texts = []
    for section in root.iter('{urn:hl7-org:v3}section'):
        code = section.find('v3:code', ns)
        if code is not None and code.get('code') == ACTIVE_SECTION:
            texts.append(' '.join(section.itertext()))
    text = re.sub(r'\s+', ' ', ' '.join(texts)).strip()
    return text or None


def listing(record):
    return {
        'ndc': record['product_ndc'],
        'form': record.get('dosage_form', '').strip().upper(),
        'since': record.get('marketing_start_date'),
        'structured': [
            [a['name'], a.get('strength', '')]
            for a in record['active_ingredients']
        ],
        'label': label_text(record['product_ndc']),
    }


def brand_key(brand):
    return re.sub(r'[^a-z0-9]', '', brand.lower())


def newton_name(brand):
    """Newton's names as one spelling: "Candid- Y" and "Candid-Y" are
    Candid-Y; "Bowel-Digestive Care" is "Bowel - Digestive Care"."""
    brand = re.sub(r'\s*-\s*', '-', brand.strip())
    return re.sub(r'(?<=[A-Za-z]{2})-(?=[A-Za-z]{2})', ' - ', brand)


def main():
    out, missing = [], []
    for brand, maker, labeler in PRODUCTS:
        records = [
            r for r in get('ndc', f'brand_name:"{brand}"')
            if r.get('brand_name', '').strip().lower() == brand.lower()
            and labeler in r.get('labeler_name', '').lower()
            and len(r.get('active_ingredients', [])) >= 2
        ]
        if not records:
            missing.append(brand)
            continue
        out.append({
            'brand': brand,
            'maker': maker,
            'listings': [listing(r) for r in sorted(records, key=lambda r: r['product_ndc'])],
        })
        print(brand, len(records))

    labeler, maker = NEWTON
    records, skip = [], 0
    while True:
        page = get('ndc', f'labeler_name:"{labeler}"', limit=1000, skip=skip)
        records += page
        if len(page) < 1000:
            break
        skip += 1000
    by_brand = {}
    for r in records:
        if len(r.get('active_ingredients', [])) < 2:
            continue
        name = newton_name(r['brand_name'])
        by_brand.setdefault(brand_key(name), (name, []))[1].append(r)
    for name, group in sorted(by_brand.values()):
        out.append({
            'brand': name,
            'maker': maker,
            'listings': [listing(r) for r in sorted(group, key=lambda r: r['product_ndc'])],
        })
        print(name, len(group))

    with open('tool/combinations_fda.json', 'w', encoding='utf-8', newline='\n') as f:
        json.dump(out, f, indent=1, ensure_ascii=False)
        f.write('\n')
    print(len(out), 'products;', 'not found:', ', '.join(missing) or 'none')


if __name__ == '__main__':
    main()
