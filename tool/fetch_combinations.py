"""Fetches the contents of well-known homeopathic combination products from
openFDA's NDC directory (the FDA's own listing of each product's active
ingredients and potencies) and writes tool/combinations_fda.json.

Run from the repository root:   python tool/fetch_combinations.py
Then:                           dart run tool/known_combinations.dart

The second step maps the FDA's substance names to Aurum's remedy names and
writes lib/domain/known_combinations.dart. Products a maker no longer lists,
or lists with fewer than two ingredients, are skipped and reported.
"""
import json, time, urllib.parse, urllib.request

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


def fetch(brand):
    query = urllib.parse.quote(f'brand_name:"{brand}"')
    url = f'https://api.fda.gov/drug/ndc.json?search={query}&limit=100'
    try:
        with urllib.request.urlopen(url, timeout=30) as response:
            return json.load(response).get('results', [])
    except urllib.error.HTTPError as error:
        if error.code == 404:
            return []
        raise


def main():
    out, missing = [], []
    for brand, maker, labeler in PRODUCTS:
        records = [
            r for r in fetch(brand)
            if r.get('brand_name', '').strip().lower() == brand.lower()
            and labeler in r.get('labeler_name', '').lower()
            and len(r.get('active_ingredients', [])) >= 2
        ]
        time.sleep(0.3)
        if not records:
            missing.append(brand)
            continue
        # The newest listing of each dosage form: a brand's pellets and its
        # ointment can hold different remedies.
        newest = {}
        for r in records:
            form = r.get('dosage_form', '').strip().upper()
            if form not in newest or r.get('marketing_start_date', '') > newest[form].get('marketing_start_date', ''):
                newest[form] = r

        def oral(form):
            return any(w in form for w in ('PELLET', 'TABLET', 'GLOBULE'))

        # Pellets and tablets first: the form most people keep is the
        # default when the form is not known. Whether two forms share a
        # formula is decided by tool/known_combinations.dart, after the
        # FDA's substance names are mapped to remedy names (DAIKON and
        # RADISH are both Raphanus sativus).
        out.append({
            'brand': brand,
            'maker': maker,
            'forms': [
                {
                    'form': form,
                    'since': newest[form].get('marketing_start_date'),
                    'ingredients': [
                        [a['name'], a.get('strength', '')]
                        for a in newest[form]['active_ingredients']
                    ],
                }
                for form in sorted(newest, key=lambda f: (not oral(f), f))
            ],
        })
    with open('tool/combinations_fda.json', 'w', encoding='utf-8', newline='\n') as f:
        json.dump(out, f, indent=1, ensure_ascii=False)
        f.write('\n')
    print(len(out), 'products;', 'not found:', ', '.join(missing) or 'none')


if __name__ == '__main__':
    main()
