#!/usr/bin/env python3
"""Writes BugRestorers/Resources/museum.json: museum rooms, repair tasks and decor variants (docs/09 1.2,
docs/10 2.5) plus the Golden Hall tasks (docs/10 4.6). Room star budgets and task cost weights are RC
(museum_rooms, museum_task_weights); this file holds content only (names, level ranges, templates, colours).

Usage: python3 -I tools/museum_content.py [--check]
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, '..', 'BugRestorers', 'Resources', 'museum.json')

# id, levels, painting hall (None = no paintings), palette (wall, accent, floor)
ROOMS = [
    ('lobby', (4, 20), None, ('#E8DCC4', '#8E1B2B', '#9C6B3E')),
    ('renaissance', (21, 50), 'renaissance', ('#D9C7A3', '#6B3E26', '#A0784C')),
    ('post_impressionism', (51, 85), 'post_impressionism', ('#E3D08A', '#2F5DA8', '#B07A3A')),
    ('dutch_golden_age', (86, 120), 'dutch_golden_age', ('#3E3A36', '#C9A227', '#5E4630')),
    ('ukiyo_e', (121, 155), 'ukiyo_e', ('#EFE6D2', '#B23A2E', '#C8B48A')),
    ('modern', (156, 190), 'modern', ('#F4F4F2', '#E04E39', '#BDBDBD')),
    ('impressionism', (191, 225), 'impressionism', ('#DDE8E3', '#7A9CC6', '#C9B79C')),
    ('romanticism', (226, 260), 'romanticism', ('#5A4A5E', '#D8B26E', '#6E5040')),
    ('baroque', (261, 295), 'baroque', ('#6E1E2B', '#E0B84F', '#4A2E1E')),
    ('russian_classics', (296, 330), 'russian_classics', ('#2F4F3F', '#D4AF37', '#7A5230')),
    ('islamic_art', (331, 365), 'islamic_art', ('#1F5F7A', '#E6C36A', '#D8C8A8')),
    ('chinese_painting', (366, 400), 'chinese_painting', ('#F1E9DA', '#A32020', '#7C5A3C')),
    ('art_nouveau', (401, 435), 'art_nouveau', ('#C8D5B9', '#8F6B2E', '#9A7B55')),
    ('sculpture_garden', (436, 470), None, ('#CFE3C8', '#7F8C8D', '#B5A58A')),
    ('masterpieces', (471, 500), 'masterpieces', ('#2A2A3A', '#F2C14E', '#3A3030')),
    # Late halls (art 313-318, one a month), 25 levels / 68 stars each like the wings; wings follow them.
    ('winter_garden', (501, 525), None, ('#DCEBE4', '#3E7C59', '#B9A37E')),
    ('clock_room', (526, 550), None, ('#4A3B2E', '#C89B3C', '#6B4A2F')),
    ('greenhouse', (551, 575), None, ('#E6F0D8', '#D9708A', '#A88B63')),
]
# Rooms with garden tasks (paths, lawn, fountain, ...) instead of hall tasks.
GARDEN_ROOMS = ('sculpture_garden', 'greenhouse')

LOBBY_TASKS = ['cash_desk', 'floor', 'cloakroom', 'signs', 'benches', 'chandelier']
ROOM_TASKS = ['floor', 'walls', 'lighting', 'benches', 'frames_wall', 'window', 'centerpiece', 'chandelier']
GARDEN_TASKS = ['paths', 'lawn', 'benches', 'fountain', 'cafe', 'lanterns', 'statues', 'pavilion']
# tasks with a premium (59 gems) variant: 3 per room (docs/09 1.2)
PREMIUM = {'lobby': [1, 3, 5], 'default': [1, 5, 7]}
PREMIUM_LOOK = {'floor': 'glowing_floor', 'window': 'stained_glass', 'centerpiece': 'fountain', 'chandelier': 'crystal_glow',
                'cloakroom': 'velvet_glow', 'signs': 'neon_gold', 'fountain': 'dancing_fountain', 'statues': 'living_marble',
                'lighting': 'aurora_light', 'paths': 'glowing_paths', 'lanterns': 'firefly_lanterns'}
MATERIALS = {
    'floor': ['oak_parquet', 'marble_tiles', 'herringbone_walnut'], 'walls': ['plaster', 'fabric', 'silk_damask'],
    'lighting': ['spotlights', 'sconces', 'brass_rails'], 'benches': ['wood', 'leather', 'velvet_gold'],
    'frames_wall': ['plain', 'molding', 'gilded_molding'], 'window': ['clear', 'arched', 'rose_window'],
    'centerpiece': ['plinth', 'vase', 'bronze_statue'], 'chandelier': ['iron', 'brass', 'crystal'],
    'cash_desk': ['wood', 'marble', 'gilded'], 'cloakroom': ['hooks', 'wardrobe', 'velvet_booth'],
    'signs': ['painted', 'enamel', 'brass'], 'paths': ['gravel', 'brick', 'mosaic'], 'lawn': ['grass', 'flowers', 'topiary'],
    'fountain': ['basin', 'tiered', 'grand'], 'cafe': ['kiosk', 'terrace', 'pavilion_cafe'],
    'lanterns': ['iron', 'paper', 'glass'], 'statues': ['stone', 'bronze', 'marble'], 'pavilion': ['wood', 'glass', 'rotunda'],
}

GOLDEN = ['golden_floor', 'golden_walls', 'golden_light', 'golden_benches', 'golden_ceiling', 'golden_pedestal']


def build():
    rooms = []
    for rid, (lo, hi), hall, (wall, accent, floor) in ROOMS:
        names = LOBBY_TASKS if rid == 'lobby' else GARDEN_TASKS if rid in GARDEN_ROOMS else ROOM_TASKS
        prem = PREMIUM['lobby'] if rid == 'lobby' else PREMIUM['default']
        tasks = []
        for i, t in enumerate(names):
            mats = MATERIALS[t]
            variants = {
                'free1': {'template': t, 'params': {'material': mats[0], 'color': wall}},
                'free2': {'template': t, 'params': {'material': mats[1], 'color': accent}},
                'luxury': {'template': t, 'params': {'material': mats[2], 'color': accent, 'shine': '1'}},
            }
            if i in prem:
                variants['premium'] = {'template': t, 'params': {'material': PREMIUM_LOOK.get(t, mats[2] + '_glow'),
                                                                 'color': accent, 'anim': 'glow'}}
            tasks.append({'key': t, 'title_key': 'museum.task.%s' % t, 'variants': variants})
        rooms.append({'id': rid, 'name_key': 'museum.room.%s' % rid, 'levels': [lo, hi], 'painting_hall': hall,
                      'palette': {'wall': wall, 'accent': accent, 'floor': floor}, 'tasks': tasks})
    intro = {'key': 'new_restoration_wall', 'title_key': 'museum.task.intro', 'painting_level': 4}
    golden = [{'index': i, 'key': k, 'title_key': 'golden.task.%s' % k,
               'variants': [{'template': k, 'params': {'material': 'gold_leaf'}},
                            {'template': k, 'params': {'material': 'rose_gold'}}]} for i, k in enumerate(GOLDEN)]
    gifts = [{'id': 'poster_starry_night', 'template': 'poster', 'params': {'painting': 'starry_night'}}]
    return {'version': 1, 'intro_task': intro, 'rooms': rooms, 'golden_hall': golden, 'decor_gifts': gifts,
            'visitor_accessories': ['bowler', 'umbrella', 'bag', 'scarf', 'camera']}


def main():
    data = build()
    text = json.dumps(data, ensure_ascii=False, indent=1, sort_keys=True) + '\n'
    if '--check' in sys.argv:
        ok = os.path.exists(OUT) and open(OUT, encoding='utf-8').read() == text
        print('museum.json', 'OK' if ok else 'OUT OF DATE')
        sys.exit(0 if ok else 1)
    with open(OUT, 'w', encoding='utf-8') as f:
        f.write(text)
    print('wrote', OUT, len(data['rooms']), 'rooms')


if __name__ == '__main__':
    main()
