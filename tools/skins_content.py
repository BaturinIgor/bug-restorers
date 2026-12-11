#!/usr/bin/env python3
"""Writes BugRestorers/Resources/skins.json: the skin catalog of docs/09 1.5 and docs/10 4.3-4.7
(legendary skins with their named animation / trail / sound presets, the Royal Collection set, rare shop
skins, legendary frames, pedestals, the mythic Leonardo). Numeric fx params are what the UI's Canvas
renderers read (durations in ms, sizes in cell fractions, counts).

Usage: python3 -I tools/skins_content.py [--check]
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, '..', 'BugRestorers', 'Resources', 'skins.json')

PRICES = {'rare': (150, None, 2500), 'epic': (400, 600, None), 'legendary': (900, 1500, None)}


def skin(id_, species, rarity, look, run, bite, trail, sfx, feast, idle, palette, fx, sources, release=None,
         set_id=None, all_species=None, sellable=True):
    gems, blestki, coins = PRICES.get(rarity, (None, None, None))
    if not sellable:
        gems = blestki = coins = None
    return {'id': id_, 'species': species, 'all_species': all_species or [species], 'rarity': rarity,
            'name_key': 'skin.%s.name' % id_, 'set_id': set_id, 'release_month': release,
            'slots': {'look': look, 'run': run, 'bite': bite, 'trail': trail, 'sfx': sfx, 'feast': feast, 'idle': idle},
            'palette': palette, 'fx': fx, 'sources': sources, 'price_gems': gems, 'price_blestki': blestki,
            'price_coins': coins, 'sellable': sellable}


LEG = [
    skin('leg_starry_ant', 'ant', 'legendary', 'starry', 'arc_comet', 'brush_dab', 'swirl', 'harp', 'starry_vortex',
         'stargaze', ['#1B2A6B', '#2E4FA3', '#F4D35E', '#9EC3E6', '#FFF3B0', '#14204F'],
         {'look': {'spiral_count': 6, 'spiral_stroke': 0.06, 'rotation_period_ms': 8000, 'stars': 3, 'twinkle_ms': 1200},
          'run': {'duration_ms': 320, 'tail_points': 10},
          'bite': {'appear_ms': 50, 'dab_w': 0.9, 'dab_h': 0.45, 'rotation_deg': 20},
          'trail': {'particles_per_cell': 3, 'arc_deg': 120, 'radius': 0.3, 'life_ms': 900, 'max_alive': 40},
          'sfx': {'decay_ms': 600},
          'feast': {'spirals': 3, 'points_per_spiral': 40, 'duration_ms': 1400, 'scale_from': 0.6, 'scale_to': 1.1, 'stars_out': 12},
          'idle': {'period_ms': 6000, 'star_len': 0.6, 'star_ms': 400}},
         ['showcase', 'tryon_onboarding'], release=0),
    skin('leg_clockwork_longhorn', 'longhorn', 'legendary', 'clockwork', 'windup', 'ratchet', 'gears', 'clock', 'clock_tower',
         'tick', ['#E2B85A', '#B8892E', '#7A5A1C', '#6B4E16', '#E8C877', '#3B2A10'],
         {'look': {'gear_big': 0.35, 'gear_small': 0.25, 'gear_rps_a': 0.5, 'gear_rps_b': 0.7, 'rivets': 6, 'teeth': 12},
          'run': {'key_turns': 2, 'key_ms': 300, 'steps': 6},
          'bite': {'gear_size': 0.25, 'gravity': 6.4},
          'trail': {'gear_size': 0.3, 'life_ms': 600, 'max_alive': 40},
          'sfx': {'tick_hz': 1200, 'tock_hz': 900, 'bell_every': 3},
          'feast': {'dial_radius': 0.45, 'ticks': 12, 'turns': 2, 'duration_ms': 1200, 'chimes': 3, 'confetti': 60},
          'idle': {'hour_chime_volume': 0.3}},
         ['showcase'], release=1),
    skin('leg_crystal_dragonfly', 'bee', 'legendary', 'crystal', 'hover_dart', 'crystal_shard', 'prism', 'glass_harmonica',
         'refraction', 'wing_shimmer', ['#E8F7FF', '#B9E3F7', '#8CC8E8', '#CFEFFF'],
         {'look': {'stretch': 1.3, 'facets': 6, 'prism_period_ms': 2400, 'wings': 4, 'wing_w': 0.9, 'wing_h': 0.25},
          'run': {'darts': 3},
          'bite': {'glass_ms': 80, 'shards': 6},
          'trail': {'hues': 6, 'width_pt': 2, 'life_ms': 500, 'max_alive': 36},
          'sfx': {'attack_ms': 30, 'detune_cents': 6},
          'feast': {'bands': 7, 'duration_ms': 1200, 'sparks': 80},
          'idle': {'period_ms': 3000}},
         ['showcase'], release=2),
    skin('leg_phoenix_caterpillar', 'caterpillar', 'legendary', 'phoenix', 'blaze', 'ember', 'ember_to_feather', 'crackle',
         'rebirth', 'smolder', ['#FFD166', '#F25C05', '#8C1C13', '#F2C14E'],
         {'look': {'flames': 3, 'flicker_hz': 12, 'scale_min': 0.9, 'scale_max': 1.1},
          'run': {'flames': 8, 'duration_ms': 300},
          'bite': {'glow_ms': 60, 'gravity': -3.0},
          'trail': {'to_feather_ms': 300, 'life_ms': 1000, 'max_alive': 40},
          'sfx': {'clicks': 4},
          'feast': {'frame_fire_ms': 600, 'feathers_per_wing': 12, 'sparks': 100},
          'idle': {'smoke_period_ms': 4000}},
         ['showcase'], release=3),
    skin('leg_faberge_scarab', 'scarab', 'legendary', 'faberge', 'egg_open', 'jeweler', 'gold_leaf', 'music_box', 'surprise',
         'polish', ['#1F5FA8', '#3D7FD0', '#E3B341', '#E0115F', '#50C878', '#FFFFFF', '#F7DC8A'],
         {'look': {'guilloche_lines': 24, 'panels': 4, 'gems': 8, 'gem_size': 0.05},
          'run': {'open_deg': 35, 'open_ms': 250},
          'bite': {'spark_rays': 4, 'spark_size': 0.3},
          'trail': {'life_ms': 1200, 'max_alive': 40},
          'sfx': {'decay_ms': 350},
          'feast': {'egg_scale': 0.6, 'jewels': 100},
          'idle': {'period_ms': 5000}},
         ['showcase', 'exhibition_treasures'], release=4),
]

MONTHS = [
    ('leg_stained_bee', 'bee', 5, ['#2B2B2B', '#C0392B', '#2E86C1', '#F1C40F', '#27AE60'],
     ('light_beam', 'colored_glass', 'light_spots', 'organ', 'rose_window')),
    ('leg_porcelain_caterpillar', 'caterpillar', 6, ['#F7F7F2', '#1F3C88'],
     ('glide', 'chip', 'blue_petals', 'porcelain_bell', 'tea_vortex')),
    ('leg_conductor_ant', 'ant', 7, ['#111111', '#FFFFFF', '#C9A227'],
     ('bow', 'baton', 'notes', 'pizzicato', 'note_fountain')),
    ('leg_astronomer_scarab', 'scarab', 8, ['#0D1B2A', '#C9A227', '#E0E1DD'],
     ('planetarium', 'star_flash', 'constellations', 'space_pad', 'armillary')),
    ('leg_ice_longhorn', 'longhorn', 9, ['#E8F6FF', '#9AD0F5', '#FFFFFF'],
     ('ice_slide', 'freeze_chip', 'snowflakes', 'sleigh', 'aurora_blizzard')),
    ('leg_jade_dragon', 'caterpillar', 10, ['#00A86B', '#D4AF37', '#C1121F'],
     ('dragon_snake', 'claw', 'cloud_swirls', 'gong', 'dragon_dance')),
    ('leg_pharaoh_scarab', 'scarab', 11, ['#26619C', '#D4AF37', '#E9C46A'],
     ('sun_rise', 'hieroglyph', 'sand', 'sistrum', 'solar_barque')),
    ('leg_monet_bee', 'bee', 12, ['#7FB3D5', '#A9DFBF', '#F5B7B1'],
     ('water_flight', 'lily_dab', 'ripples', 'flute', 'lily_pond')),
]
for id_, sp, month, pal, (run, bite, trail, sfx, feast) in MONTHS:
    LEG.append(skin(id_, sp, 'legendary', id_[4:], run, bite, trail, sfx, feast, 'shimmer', pal,
                    {'trail': {'life_ms': 800, 'max_alive': 40}, 'feast': {'particles': 100, 'duration_ms': 1400}},
                    ['showcase'], release=month))

# Winter Tale (Dec 15 .. Jan 11 holiday events, art 283-284): event grand prizes, never sold.
#   leg_snowflake_ant: final free-track step of a winter event pass (LiveEvents.tiers, .pass).
#   leg_gingerbread_ladybug: "done" reward of a winter puzzle / stamp event.
# No set_id (a 2-skin set would change set bonuses); season / release_date mark the holiday season.
WINTER = [
    skin('leg_snowflake_ant', 'ant', 'legendary', 'snowflake', 'ice_slide', 'freeze_chip', 'snowflakes', 'sleigh',
         'aurora_blizzard', 'shimmer', ['#BFE6FF', '#2E5D9A', '#FFFFFF'],
         {'trail': {'life_ms': 800, 'max_alive': 40}, 'feast': {'particles': 100, 'duration_ms': 1400}},
         ['event_winter_pass'], release=0, sellable=False),
    skin('leg_gingerbread_ladybug', 'ladybug', 'legendary', 'gingerbread', 'hop', 'cookie_crumb', 'sprinkles', 'jingle',
         'cookie_shower', 'shimmer', ['#B5713A', '#FFFFFF', '#E74C3C'],
         {'trail': {'life_ms': 800, 'max_alive': 40}, 'feast': {'particles': 100, 'duration_ms': 1400}},
         ['event_winter_puzzle', 'event_winter_stamp'], release=0, sellable=False),
]
for _w in WINTER:
    _w['season'] = 'winter'
    _w['release_date'] = '2026-12-15T00:00:00Z'

# Seasonal event grand prizes after winter (art 291 / 298), never sold. Appended to skins.json by hand
# (this script is behind the bundled catalog: do not regenerate skins.json from it); kept here for the record.
#   leg_archaeologist_scarab: last floor of "Storeroom Secrets" (dig, LiveEventsDigBoard.swift).
#   leg_valentine_ladybug: last lap of the Valentine "Museum Walk" dice board (board, theme "valentine").
#   leg_golden_ladybug: lap 100 of any "Museum Walk" board (the super-rare milestone grand prize).
SEASONAL = [
    skin('leg_archaeologist_scarab', 'scarab', 'legendary', 'archaeologist_scarab', 'clay_march', 'pottery_shard',
         'clay_dust', 'wood', 'solar_barque', 'polish', ['#C8A26B', '#6B4A2B', '#F2D27A'],
         {'trail': {'life_ms': 800, 'max_alive': 40}, 'feast': {'particles': 100, 'duration_ms': 1400}},
         ['event_dig'], release=0, sellable=False),
    skin('leg_valentine_ladybug', 'ladybug', 'legendary', 'valentine_ladybug', 'hop', 'cameo_jewel', 'rose_petals', 'harp',
         'rose_window', 'blink', ['#E0475B', '#FFFFFF', '#F7B6C2'],
         {'trail': {'life_ms': 800, 'max_alive': 40}, 'feast': {'particles': 100, 'duration_ms': 1400}},
         ['event_board_valentine'], release=0, sellable=False),
    # leg_golden_ladybug: lap-100 milestone of every "Museum Walk" board (BoardMilestones.swift, RC board_milestones).
    skin('leg_golden_ladybug', 'ladybug', 'legendary', 'golden_ladybug', 'hop', 'jeweler', 'gold_leaf', 'music_box',
         'surprise', 'shimmer', ['#E3B341', '#7A4E12', '#FFF1B8'],
         {'trail': {'life_ms': 800, 'max_alive': 40}, 'feast': {'particles': 100, 'duration_ms': 1400}},
         ['event_board_milestone'], release=0, sellable=False),
    skin('leg_spring_caterpillar', 'caterpillar', 'legendary', 'spring_caterpillar', 'blossom_crawl', 'leaf_nibble',
         'blossom_petals', 'flute', 'cherry_blossom_storm', 'blink', ['#8FD9A8', '#FFFFFF', '#F6D55C'],
         {'trail': {'life_ms': 800, 'max_alive': 40}, 'feast': {'particles': 100, 'duration_ms': 1400}},
         ['event_merge'], release=0, sellable=False),
]
SEASONAL[0]['season'] = 'storeroom'
SEASONAL[0]['release_date'] = '2027-01-18T00:00:00Z'
SEASONAL[1]['season'] = 'valentine'
SEASONAL[1]['release_date'] = '2027-02-01T00:00:00Z'
SEASONAL[2]['season'] = 'spring'
SEASONAL[2]['release_date'] = '2027-02-15T00:00:00Z'

ROYAL = [
    ('set_royal_guard', 'ant', ['#B22234', '#D4AF37', '#111111'], ('march', 'drumstick', 'fleur_de_lis', 'snare')),
    ('set_royal_chancellor', 'longhorn', ['#5B2A86', '#FFFFFF', '#111111', '#D4AF37'], ('stately', 'wax_seal', 'parchment', 'harpsichord')),
    ('set_royal_empress', 'bee', ['#0F4D3A', '#D4AF37'], ('parade_flight', 'bee_emblem', 'golden_bees', 'harpsichord_high')),
    ('set_royal_lady', 'caterpillar', ['#F4B6C2', '#FFFFFF'], ('curtsy', 'fan_open', 'rose_petals', 'celesta')),
    ('set_royal_king', 'scarab', ['#1D2B64', '#D4AF37'], ('train_entrance', 'scepter', 'gold_dust', 'trumpet')),
]
EPIC = [skin(i, sp, 'epic', i[4:], run, bite, trail, sfx, None, 'nod', pal,
             {'trail': {'life_ms': 700, 'max_alive': 30}}, ['showcase'], release=0, set_id='royal')
        for i, sp, pal, (run, bite, trail, sfx) in ROYAL]

RARE_LOOKS = [('rare_moss_ant', 'ant', ['#4F7F35', '#A3C585'], 'petals'), ('rare_ink_longhorn', 'longhorn', ['#1F2A44', '#5B9BD5'], 'ink'),
              ('rare_honey_bee', 'bee', ['#F2A33A', '#6B4E16'], 'gold'), ('rare_berry_caterpillar', 'caterpillar', ['#C8402E', '#F5B7B1'], 'confetti'),
              ('rare_moon_scarab', 'scarab', ['#3F6FA8', '#E0E1DD'], 'stars'), ('rare_snow_ant', 'ant', ['#E8F6FF', '#9AD0F5'], 'snow'),
              ('rare_neon_bee', 'bee', ['#7B5CFF', '#3DDC97'], 'neon'), ('rare_bubble_caterpillar', 'caterpillar', ['#9AD0F5', '#FFFFFF'], 'bubbles'),
              ('rare_note_longhorn', 'longhorn', ['#111111', '#F6D88A'], 'notes'), ('rare_dust_scarab', 'scarab', ['#B07A3A', '#E4D0AE'], 'dust')]
RARE = [skin(i, sp, 'rare', i[5:], None, None, trail, None, None, 'blink', pal, {'trail': {'life_ms': 400, 'max_alive': 24}},
             ['shop_rotation', 'masterpiece', 'ad_seals']) for i, sp, pal, trail in RARE_LOOKS]

MYTH = skin('myth_leonardo_2027', 'ant', 'mythic', 'codex_sketch', 'sketch_in', 'silverpoint', 'codex', 'lute', 'vitruvian', 'ponder',
            ['#E8D9B5', '#6B4A2B', '#7A1F1F', '#C0C0C0', '#F2C14E'],
            {'look': {'hatch_pt': 1, 'aura_alpha': 0.3}, 'run': {'draw_ms': 300}, 'trail': {'life_ms': 900, 'max_alive': 40},
             'feast': {'draw_ms': 800, 'sheets': 12}, 'idle': {'period_ms': 7000}},
            ['year_album'], release=11, all_species=['ant', 'longhorn', 'bee', 'caterpillar', 'scarab'], sellable=False)

FRAMES = [('frame_faberge', 0, {'gems': 8, 'flash_period_ms': 6000}), ('frame_cherubs', 3, {'wing_deg': 8, 'wing_hz': 1}),
          ('frame_aurora', 6, {'flow_ms': 20000}), ('frame_stained', 9, {'light_spots': 6}), ('frame_vine', 12, {'grow_ms': 1500})]
PEDESTALS = [('pedestal_malachite', 0, True), ('pedestal_musicbox', 2, True), ('pedestal_crystal', 5, True),
             ('pedestal_cloud', 8, True), ('pedestal_throne', 0, False)]


def cosmetic(id_, kind, month, fx, sellable=True, rarity='legendary'):
    g, b = (300, 500) if kind == 'frame' else (250, 400)
    return {'id': id_, 'kind': kind, 'name_key': 'cosmetic.%s.name' % id_, 'rarity': rarity, 'release_month': month,
            'price_gems': g if sellable else None, 'price_blestki': b if sellable else None, 'fx': fx, 'sellable': sellable}


def build():
    cos = [cosmetic(i, 'frame', m, fx) for i, m, fx in FRAMES]
    cos += [cosmetic(i, 'pedestal', m, {}, sellable=s) for i, m, s in PEDESTALS]
    cos.append({'id': 'frame_golden_family', 'kind': 'frame', 'name_key': 'cosmetic.frame_golden_family.name', 'rarity': 'rare',
                'release_month': 0, 'price_gems': None, 'price_blestki': None, 'fx': {}, 'sellable': False})
    sets = [{'id': 'royal', 'name_key': 'skinset.royal.name', 'skin_ids': [e['id'] for e in EPIC],
             'bonus3': 'visitors_crowns', 'bonus5_feast': 'coronation', 'bonus5_decor': 'pedestal_throne',
             'bonus5_frame': 'profile_royal'}]
    return {'version': 1, 'skins': LEG + EPIC + RARE + [MYTH] + WINTER + SEASONAL, 'sets': sets, 'cosmetics': cos}


def main():
    text = json.dumps(build(), ensure_ascii=False, indent=1, sort_keys=True) + '\n'
    if '--check' in sys.argv:
        ok = os.path.exists(OUT) and open(OUT, encoding='utf-8').read() == text
        print('skins.json', 'OK' if ok else 'OUT OF DATE')
        sys.exit(0 if ok else 1)
    with open(OUT, 'w', encoding='utf-8') as f:
        f.write(text)
    d = build()
    print('wrote', OUT, len(d['skins']), 'skins', len(d['cosmetics']), 'cosmetics')


if __name__ == '__main__':
    main()
