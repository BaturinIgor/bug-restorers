#!/usr/bin/env python3
"""Remote Config defaults in three places, kept identical (docs/09 section 9, docs/10 section 5.6):

  tools/remote_config_defaults.json             (Firebase console template, the master)
  BugRestorers/Resources/RemoteConfigDefaults.plist
  BugRestorers/GameCore/RCFallbacks.swift       (generated: RCKey.fallback reads it first)

Usage:
  python3 -I tools/rc_sync.py            # apply V2 below to the JSON, regenerate plist + Swift
  python3 -I tools/rc_sync.py --check    # verify the three places agree (exit 1 otherwise)

`events_schedule` is the only key whose Swift fallback is "[]" (the calendar lives in the plist / JSON).
"""
import json
import os
import plistlib
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
JSON_PATH = os.path.join(HERE, 'remote_config_defaults.json')
PLIST_PATH = os.path.join(ROOT, 'BugRestorers', 'Resources', 'RemoteConfigDefaults.plist')
SWIFT_PATH = os.path.join(ROOT, 'BugRestorers', 'GameCore', 'RCFallbacks.swift')
SWIFT_ENUM = os.path.join(ROOT, 'BugRestorers', 'GameCore', 'RemoteConfigService.swift')

J, N, B, S = 'JSON', 'NUMBER', 'BOOLEAN', 'STRING'

# key: (valueType, value string, description). Values exactly as in the docs.
V2 = {
    # ---- docs/09 9.1 changed keys
    'economy_start': (J, '{"coins":200,"lives":4,"boosters":{"ladybug":1,"magnifier":1,"undo":1},"packs":{"common":1}}',
                      'Start bundle (09 9.1). The common pack is held until the firstPacks beat (level 10)'),
    'reward_level_coins_base': (N, '20', 'Level coins base (09 9.1; round 12: 10 -> 20, a 3-star win = 50)'),
    'reward_level_coins_per_star': (N, '10', 'Level coins per star (09 9.1; round 12: 5 -> 10)'),
    'continue_cost_coins': (N, '900', 'First continue of an attempt for coins (09 1.1; 900 -> 600 -> 900 round 8: coins were never a constraint)'),
    'gems_continue_prices': (J, '[45,89,139]', 'Gem price of the 1st / 2nd / 3rd continue of an attempt (round 8: 39/79/129 -> 45/89/139, rescue = #1 IAP driver)'),
    'booster_price_ladybug': (N, '270', 'Coin price of one ladybug (round 12: 450 -> 270, all coin prices x0.6)'),
    'booster_price_magnifier': (N, '180', 'Coin price of one magnifier (round 12: 300 -> 180)'),
    'booster_price_undo': (N, '180', 'Coin price of one undo (round 12: 300 -> 180)'),
    'gems_booster_prices': (J, '{"ladybug":29,"magnifier":19,"undo":19,"net":19,"anthill":45,"xray":35,"vacuum":49,"rainbow":79}',
                            'Gem price of one booster'),
    'lives_refill_cost_coins': (N, '900', 'Refill lives for coins'),
    'lives_max': (N, '4', 'Max lives (round 9: 5 -> 4 with regen 40 -> 30 min: lives were never a limit, the median player ended every day with 5)'),
    'lives_regen_min': (N, '30', 'Minutes per regenerated life (round 9: 40 -> 30, 4 lives = 2 h). VIP uses vip_regen_min'),
    'ads_daily_cap': (N, '15', 'Hard cap of rewarded videos per day (09 4.1)'),
    'ads_inter_cooldown_sec': (N, '300', 'Seconds between interstitials'),
    'ad_ladder': (J, '[{"step":1,"reward":{"coins":50}},{"step":3,"reward":{"chest":"ad_goal"}},{"step":5,"reward":{"coins":50,"boosters":{"undo":1}}},{"step":8,"reward":{"coins":80,"packs":{"single":1}}},{"step":12,"reward":{"gems":8,"packs":{"rare":1},"week_seal":1}}]',
                  'Ad ladder 1/3/5/8/12 (09 4.2; round 8: 2 boosters -> 1, ad watchers held 26 boosters on day 30)'),
    'gems_skin_price': (N, '400', 'Legacy (old clients): replaced by skin_prices'),
    'offers': (J, '[{"id":"starter","trigger":"starter","product":"starter_pack","min_level":5,"duration_h":48,"min_session":2},{"id":"boss_gems","trigger":"boss_fail","product":"gems","gems":99,"reward":{"boosters":{"anthill":2,"vacuum":1},"unlimited_lives_min":30},"threshold":2},{"id":"boss_s","trigger":"boss_fail","product":"offer_boss_s","threshold":2,"segments":["nonpayer","minnow","lapsed"]},{"id":"boss_m","trigger":"boss_fail","product":"offer_boss_m","threshold":2,"segments":["dolphin"]},{"id":"boss_l","trigger":"boss_fail","product":"offer_boss_l","threshold":2,"segments":["whale"]},{"id":"set_last_silver","trigger":"set_last_card","product":"gems","gems":150,"reward":{"jokers":{"silver":1}}},{"id":"set_last_gold","trigger":"set_last_card","product":"joker_bundle","max_rarity_missing":5},{"id":"lives_out","trigger":"lives_out","product":"lives_unlimited_1h","threshold":2,"segments":["nonpayer","minnow","lapsed"]},{"id":"pass_mid","trigger":"pass_mid","product":"event_pass","day":7,"min_steps":12},{"id":"lapsed","trigger":"lapsed_return","product":"gems_s","segments":["lapsed"]},{"id":"collector","trigger":"collector_monthly","product":"collector_monthly","segments":["whale"]},{"id":"event_finish","trigger":"event_almost_done","product":"event_finish"}]',
               'Personal offers (09 1.8 + 10 change 14; Dec 9: event_finish in the last 48 h of an event at 60-99%)'),
    'year_album': (J, '{"year_id":"2027","seasons":["spring","summer","autumn","winter","bloom","harvest"],"sets_per_season":12,"milestones":[{"sets":12,"reward":{"gems":50,"packs":{"rare":2}}},{"sets":24,"reward":{"gems":75,"packs":{"gold":1}}},{"sets":36,"reward":{"gems":100,"packs":{"gold":1},"coins":5000}},{"sets":48,"reward":{"gems":125,"packs":{"gold":2}}},{"sets":60,"reward":{"gems":150,"packs":{"gold":2},"coins":10000}}],"final":{"sets":72,"reward":{"gems":500,"packs":{"gold":5},"skins":["legend_2027"]}},"mythic":{"skin":"myth_leonardo_2027","unique_per_season":70,"min_seasons":3}}',
                   'Yearly album: seasons, milestones, final reward, mythic Leonardo (10 4.7)'),
    # ---- docs/09 9.2 new keys
    'combo_bonus_cap': (N, '20', 'Cap of the combo bonus coins'),
    'level_chest': (J, '{"every":10,"coins":50,"boosters":0,"packs":{"common":1},"coins_per_100_levels":10,"coins_growth_max":100}', 'Chest of every 10th level (round 8: no booster, free boosters were imba; round 14: +coins_per_100_levels coins per 100 levels, at most coins_growth_max)'),
    'daily_reward_cycle': (J, '[{"coins":100},{"packs":{"common":1}},{"coins":150},{"packs":{"rare":1}},{"coins":200},{"packs":{"common":1}},{"coins":300,"packs":{"rare":1},"gems":5,"boosters":{"ladybug":1}}]',
                           '7-day daily reward cycle (Dec 9: coins 100/200/300 -> 60/120/200)'),
    'daily_tasks_reward': (J, '{"tokens_per_task":6,"coins_per_task":30}', 'Reward of one daily task (round 8: 6 tokens = exactly 1 pass step)'),
    'pass_unlock_level': (N, '30', 'Season pass from this level'),
    'pass_tracks': (J, '{"free":{"coins_per_step":25,"booster_every":5,"rare_pack_every":10,"gems_at":{"10":5,"20":5,"30":5}},"gold":{"coins_per_step":120,"booster_every":2,"gold_pack_every":10,"gems_at":{"10":20,"20":20,"30":20},"skin_at":30,"skin_rarity":"epic"}}',
                    'Season pass tracks at 10 tokens per step'),
    'continue_packages': (J, '[[2,0],[2,1],[3,2]]', '[charges, ladybugs] of the 1st / 2nd / 3rd continue'),
    'continue_coins_max_per_attempt': (N, '1', 'Continues payable with coins per attempt'),
    'ads_continue_per_attempt': (N, '1', 'Continues payable with a video per attempt'),
    'ads_continue_first_attempt_only': (B, 'true', 'Round 9: the video continue (free rescue) only on the first attempt of a level; retries rescue with coins / gems or cost a life'),
    'rescue_near_cells': (N, '5', '"Almost!" header: cells left'),
    'rescue_near_pct': (N, '10', '"Almost!" header: percent of the level cells left'),
    'booster_price_net': (N, '180', 'Coin price of the Net (round 12: 300 -> 180)'),
    'booster_price_anthill': (N, '420', 'Coin price of the Anthill (round 12: 700 -> 420)'),
    'booster_price_xray': (N, '300', 'Coin price of the X-ray magnifier (round 12: 500 -> 300)'),
    'booster_unlock_levels': (J, '{"ladybug":6,"undo":13,"magnifier":13,"net":35,"anthill":45,"xray":70,"vacuum":90,"rainbow":130}',
                              'Booster unlock levels (10 change 7)'),
    'booster_unlock_gift': (N, '2', 'Boosters gifted on unlock (anthill on level 44)'),
    'booster_inventory_cap': (N, '9', 'Stock cap per booster'),
    'booster_overflow_coins': (N, '25', 'Coins per booster over the cap (Dec 9: 50 -> 25)'),
    'level_start_max_boosters': (N, '2', 'Pre-level boosters per launch'),
    'xray_moves': (N, '2', 'X-ray: optimal moves shown'),
    'xray_node_limit': (N, '400000', 'X-ray: solver node limit'),
    'anthill_charges': (N, '2', 'Anthill: extra charges'),
    'boss_levels': (J, '{"fixed":[30,45],"every":25,"from":75,"extra_every":40,"extra_from":220}', 'Boss levels (09 3)'),
    'boss_coins_mult': (N, '3', 'Boss: coin multiplier of the first win'),
    'boss_bonus_stars': (N, '1', 'Boss: museum stars of the first win'),
    'boss_tokens': (N, '3', 'Boss: event tokens of the first win'),
    'boss_mercy_after_fails': (N, '4', 'Boss mercy: +1 charge after this many fails in a row (once)'),
    'ads_soft_cap': (N, '10', 'Voluntary rewarded videos per day'),
    'ads_life_daily_cap': (N, '3', 'Lives for video per day'),
    'ads_double_daily_cap': (N, '1', 'x2 coins for video per day'),
    'ads_double_rule': (S, '3stars_or_boss', 'x2 coins only on 3 stars or a boss (or "any")'),
    'ads_inter_daily_cap': (N, '0', 'Interstitials per day (Dec 10: off at launch, Igor; RC can turn on for a test group)'),
    'ads_inter_min_level': (N, '40', 'No interstitial before this level (Dec 9: -> 40)'),
    'ads_inter_after_rewarded_sec': (N, '300', 'No interstitial this long after a rewarded'),
    'ads_inter_min_wins_in_session': (N, '2', 'Interstitial not before this win of the session'),
    'ads_inter_after_boss': (B, 'false', 'Interstitial after a boss win'),
    'ad_goal_chest': (J, '{"coins":21,"packs":{"single":1},"booster_chance":0.5}', 'Daily goal chest (ladder step 3; Dec 9: coins -30%, 30 -> 21)'),
    'ad_chest': (J, '{"seals":20,"reward":{"gems":5,"packs":{"rare":1},"boosters":{"vacuum":1}}}', 'Patron piggy bank'),
    'ad_week_seals_for_exclusive': (N, '3', 'Week seals for the exclusive card'),
    'museum_enabled': (B, 'true', 'Museum is the home screen'),
    'museum_unlock_level': (N, '4', 'Museum from this level'),
    'museum_rooms': (J, '[{"id":"lobby","stars":50,"tasks":6,"task_costs":[5,6,8,9,10,12],"intro_free":true},{"id":"renaissance","stars":75},{"id":"post_impressionism","stars":63},{"id":"dutch_golden_age","stars":63},{"id":"ukiyo_e","stars":75},{"id":"modern","stars":81},{"id":"impressionism","stars":75},{"id":"romanticism","stars":81},{"id":"baroque","stars":81},{"id":"russian_classics","stars":81},{"id":"islamic_art","stars":81},{"id":"chinese_painting","stars":81},{"id":"art_nouveau","stars":81},{"id":"sculpture_garden","stars":81},{"id":"masterpieces","stars":56},{"id":"winter_garden","stars":68},{"id":"clock_room","stars":68},{"id":"greenhouse","stars":68}]',
                     'Museum rooms (09 1.2, 10 change 10); tasks default 8'),
    'museum_task_weights': (J, '[0.08,0.10,0.11,0.12,0.13,0.14,0.15,0.17]', 'Share of the room budget per task'),
    'decor_luxury_coins': (J, '{"base":600,"per_level":6,"max":2400}', 'Luxury decor price (round 8: 600 + 6/level, the coin goal of the museum; round 14: a ceiling "max", the price was 3600 on level 500 and kept growing)'),
    'decor_premium_gems': (N, '59', 'Premium decor price (3 per room)'),
    'museum_cash': (J, '{"per_visitor_hour":2,"cap":50,"from_level":20,"vip_mult":2}', 'Museum cash desk (Dec 9: 1/h cap 30 -> 5/h cap 150; round 8: 2/h cap 50, passive coins were 14% of income)'),
    'photo_enabled': (B, 'true', 'Restore your photo'),
    'photo_unlock_level': (N, '20', 'Photo unlock (UI reveal is ui_reveal_levels.photo)'),
    'photo_free_per_week': (N, '1', 'Free photos per ISO week'),
    'vip_photo_per_week': (N, '3', 'Free photos per ISO week for VIP'),
    'photo_extra_gems': (N, '90', 'Gem price of an extra photo'),
    'photo_link_base': (S, 'https://bugrestorers.app/r/', 'Challenge link base'),
    'joker_silver_gems': (N, '150', 'Silver joker price'),
    'joker_min_set_cards': (N, '7', 'Joker only for sets with at least this many cards'),
    'joker_max_per_season': (N, '3', 'Jokers per season'),
    'skin_prices': (J, '{"rare":150,"rare_coins":2500,"epic":400,"legendary":900}', 'Skin prices (epic/legendary read from showcase.prices)'),
    'skin_shop_rotation': (J, '{"rare":2,"epic":1}', 'Weekly skin shop rotation (legendaries live in the showcase)'),
    'masterpiece_archive_after_days': (N, '60', 'Masterpiece archive delay'),
    'masterpiece_archive_gems': (N, '99', 'Masterpiece from the archive'),
    'vip_archive_per_month': (N, '1', 'Free archive masterpieces per month for VIP'),
    'offers_global': (J, '{"per_session":1,"per_day":2,"same_trigger_hours":72,"ignore_pause_after":3,"ignore_pause_days":7,"quiet_after_purchase_hours":24,"min_day":3,"min_day_exempt":["starter","boss_fail"],"first_session_quiet":true}',
                      'Offer coolers'),
    'segments': (J, '{"lapsed_days":14,"minnow_max":10,"dolphin_max":50}', 'Payer segments (USD in 30 days)'),
    'ui_reveal_levels': (J, '{"top_bar":3,"museum":4,"today":9,"collections":10,"skins":10,"shop":10,"golden_hall_teaser":18,"museum_cash":20,"ad_ladder":21,"photo":22,"events":17,"gems":25,"pass":30,"level_start_popup":30,"vip":40,"daily_puzzle":25,"masterpiece":60}',
                         'Feature reveal levels (10 2.3)'),
    'popup_session_start_max': (N, '1', 'Automatic popups at session start'),
    'home_badges_max': (N, '2', 'Red badges on the home screen at once, Fame and Greenhouse medallions and the tab bar included (round 14)'),
    # ---- docs/10 5.6 new keys
    'onboarding': (J, '{"enabled":true,"quick_win_levels":3,"museum_intro_skippable":false,"att_min_level":22,"att_min_session":2,"tryon_level":8,"tryon_skin":"leg_starry_ant","tryon_retry_after_level":12,"first_pack_guarantee":{"species":"ant","rarity":2},"first_hard_level":13,"first_hard_gift":{"boosters":{"magnifier":2,"undo":2,"ladybug":1}},"first_rescue_free":true,"race_teaser_level":17,"race_teaser_fallback_min":22,"golden_teaser_fallback_min":26,"parcel_level":19,"parcel_fallback_min":26,"next_bug_hint":true,"session_gap_min":5,"session_max_min":45}',
                   'First session (10 section 2); enabled=false restores 09'),
    'day2_gift': (J, '{"reward":{"packs":{"rare":1},"coins":150,"decor":"poster_starry_night"},"min_hours":8,"ready_hour":6}', 'Day-2 parcel'),
    'race_tutorial': (J, '{"delay_min":10,"wait_hours":24,"goal":4,"duration_min":60,"bot_skill":[0.45,0.55,0.65,0.75],"rewards":[{"packs":{"gold":1},"coins":100},{"packs":{"rare":1}},{"coins":50},{"coins":50},{"coins":50}]}',
                      'Tutorial race'),
    'notifications_ask': (J, '{"placement":"race_teaser","fallback_level":20,"fallback_min":22,"retry":"parcel_claim","window":[9,21],"max_per_day":2}',
                          'Notification permission ask and window (10 change 13)'),
    'ads_inter_min_session': (N, '2', 'No interstitial in session 1'),
    'blestki_sources': (J, '{"gold_frame":2,"boss_first_win":5,"room_done":10,"masterpiece_done":10}', 'Blestki for mastery'),
    'museum_room_done_reward': (J, '{"coins":300,"gems":10,"blestki":25,"packs":{"rare":1},"bonus_every":3,"bonus":{"packs":{"gold":1}}}', 'Hall open reward (round 14: was 10 blestki + a common pack); every bonus_every-th hall (by its position) adds "bonus"'),
    'showcase': (J, '{"hero_rotation_days":14,"prices":{"legendary":{"gems":900,"blestki":1500},"epic":{"gems":400,"blestki":600},"frame":{"gems":300,"blestki":500},"pedestal":{"gems":250,"blestki":400}},"set_rest_discount":0.2,"archive_after_days":60,"tryon_daily_max":3,"tryon_per_item_hours":24,"blestki_from_level":10,"gems_from_level":25,"launch_date":"2026-12-12"}',
                 'Legends showcase'),
    'golden_hall': (J, '{"enabled":true,"gold_frames_required":12,"tasks_blestki":[100,150,200,200,250,300],"tasks_gems":[60,90,120,120,150,180],"slots":12,"expansion_prices":{"blestki":[250,400],"gems":[150,240]},"complete_reward":{"packs":{"gold":1},"title":"golden_keeper"}}',
                    'Golden Hall'),
    # ---- soft launch switch for the new SKUs (09 1.8: only offer_boss_s and joker_bundle at soft launch)
    'products_v2_enabled': (J, '["offer_boss_s","joker_bundle"]', 'New SKUs on sale (others after 4 weeks)'),
    # ---- docs/09 13 "конфетка" (GameCore/Treats.swift)
    'lucky_wheel': (J, '{"min_level":6,"ad_spins":2,"pity":12,"sectors":[{"reward":{"coins":40},"weight":24},{"reward":{"boosters":{"magnifier":1}},"weight":4},{"reward":{"coins":80},"weight":20},{"reward":{"boosters":{"net":1}},"weight":10},{"reward":{"packs":{"single":1}},"weight":20},{"reward":{"coins":150},"weight":10},{"reward":{"boosters":{"ladybug":1}},"weight":2},{"reward":{"gems":10},"weight":3,"big":true}]}',
                    'Lucky wheel: 1 free spin/day + ad_spins; 8 sectors clockwise from the top; pity = spins until the big sector is forced'),
    'surprise_chest': (J, '{"every":10,"offset":5,"min_level":15,"rolls":1,"pool":[{"reward":{"coins":120},"weight":40},{"reward":{"packs":{"common":1}},"weight":25},{"reward":{"boosters":{"vacuum":1}},"weight":5},{"reward":{"gems":8},"weight":8,"big":true},{"reward":{"boosters":{"rainbow":1}},"weight":5,"big":true}]}',
                       'Surprise chest on levels offset + k*every (15, 25...), between level chests; rolls distinct prizes'),
    'foil_cards': (J, '{"chance":0.04,"min_rarity":2,"blestki_bonus":2}', 'Foil card chance per pack card (cosmetic) and blestki bonus'),
    'near_miss_offer': (J, '{"enabled":true,"min_level":15,"max_cells_left":3,"daily_cap":1,"cooldown_h":20,"moves":5,"reward":{"boosters":{"ladybug":1}}}',
                        'Near-miss $0.99 offer (product near_miss) after a fail with few cells left'),
    'review_prompt': (J, '{"enabled":true,"min_level":20,"min_sessions":3,"cooldown_days":120,"purchase_grace_h":24}',
                      'System rating sheet at happy moments only (Feedback.swift, docs/09 16)'),
    'lb_weekly_reward': (J, '{"top_pct":10,"min_players":20,"reward":{"gems":30}}',
                         'Top % of last week on lb.weekly_stars get the reward once (Leaderboards.swift)'),
    'album_season_end': (S, '2027-02-08T00:00:00Z', 'End of the first album season (id stays "spring", shown as Winter; ~8 weeks from 2026-12-14)'),
    'vip_daily_gems': (N, '20', 'VIP daily gems (15 -> 8 -> 12 -> 20 round 6; VIP also gets 1 free continue a day)'),
    'pack_odds': (J, '{"rarity_weights":[50,28,14,6,2],"packs":{"single":{"cards":1,"min_rarity":1},"common":{"cards":3,"min_rarity":1},"rare":{"cards":4,"min_rarity":3},"gold":{"cards":6,"min_rarity":4}}}', 'Card pack odds (Dec 10: more cards for F2P album progress)'),
    'event_tokens_to_coins': (N, '2', 'Coins per event token earned while no season pass is running'),
    'story_enabled': (B, 'true', 'Story dialogs: curator / villains before levels (Story.swift, docs/09 14)'),
    'story_chapters': (B, 'true', 'Round 14: the story follows the museum halls, one chapter and villain per hall (StoryChapters.swift); false = the 1.1.0 beats'),
    'boss_presence': (B, 'true', 'Round 14: the hall villain sits on the board frame on boss levels with a health bar of the cells left (display only, rules unchanged)'),
    # ---- "Museum Walk" lap milestones beyond the lap tiers (BoardMilestones.swift, tools/sim_board.py)
    'board_milestones': (J, '{"daily_rolls":4,"daily_rolls_long":0,"long_event_days":10,"pack_rolls":10,"pack_gems":60,"pack_limit":25,"grand_skin":"leg_golden_ladybug","milestones":[{"lap":10,"rolls":5,"reward":{"coins":200}},{"lap":15,"rolls":5,"reward":{"gems":5,"packs":{"common":1}}},{"lap":20,"rolls":8,"reward":{"coins":300,"packs":{"rare":1}}},{"lap":25,"rolls":8,"reward":{"gems":10,"boosters":{"ladybug":1}}},{"lap":30,"rolls":10,"reward":{"coins":500,"packs":{"rare":1}}},{"lap":35,"rolls":15,"reward":{"gems":15,"boosters":{"magnifier":2}}},{"lap":40,"rolls":20,"reward":{"packs":{"gold":1}}},{"lap":45,"rolls":25,"reward":{"gems":20,"packs":{"rare":1}}},{"lap":50,"rolls":30,"reward":{"coins":1000,"gems":30,"packs":{"gold":1}}},{"lap":75,"rolls":40,"reward":{"gems":50,"packs":{"gold":2}}},{"lap":100,"rolls":0,"reward":{"gems":100,"packs":{"gold":2},"skins":["leg_golden_ladybug"]}}]}',
                         'Dice board: milestone laps (rewards + bonus rolls; lap 100 = exclusive skin, never sold), free daily rolls (events <= long_event_days), roll packs for gems'),
    # ---- paid gem piggy bank (GameCore/GemPiggy.swift): round 12, min_open 150 -> 250 (150 for $2.99 was worse than the base pack)
    'gem_piggy': (J, '{"enabled":true,"per_win":5,"three_star_bonus":2,"cap":360,"min_open":250}',
                  'Paid gem piggy bank: per_win, three_star_bonus, cap, min_open, enabled'),
    # ---- «Теплица» (GameCore/Greenhouse.swift, docs/16-greenhouse.md, tools/sim_greenhouse.py)
    'greenhouse': (J, '{"enabled":true,"min_level":18,"start_plots":3,"plots":[{"coins":500,"level":20},{"coins":1000,"level":35},{"coins":1800,"level":55},{"coins":2800,"level":80},{"coins":4000,"level":110},{"coins":6000,"level":150}],"tiers":[{"seed":30,"need":2,"nectar":1,"petals":2,"visitor":0,"unlock_pages":0},{"seed":80,"need":3,"nectar":2,"petals":4,"visitor":0,"unlock_pages":6},{"seed":160,"need":3,"nectar":3,"petals":6,"visitor":0.05,"unlock_pages":6},{"seed":280,"need":4,"nectar":5,"petals":10,"visitor":0.15,"unlock_pages":7},{"seed":600,"need":5,"nectar":8,"petals":16,"visitor":0.35,"unlock_pages":7}],"grow_mult":1,"petal_mult":1,"water_cut":0.2,"ad_skip_min":45,"ad_daily_cap":3,"gem_minutes_per_gem":8,"nectar_skip_min":60,"nectar_per_skip":6,"nectar_per_life":15,"petal_packs":[{"petals":40,"pack":"common"},{"petals":120,"pack":"rare"}],"daily_gift":true,"visitor_pool":[{"reward":{"blestki":5},"weight":40},{"reward":{"packs":{"rare":1}},"weight":30},{"reward":{"gems":5},"weight":20},{"reward":{"packs":{"gold":1}},"weight":10,"big":true}],"milestones":[{"pages":4,"reward":{"gems":5,"packs":{"common":1}}},{"pages":8,"reward":{"packs":{"rare":1}}},{"pages":12,"reward":{"gems":10,"boosters":{"ladybug":1}}},{"pages":16,"reward":{"packs":{"rare":2}}},{"pages":20,"reward":{"gems":20,"packs":{"gold":1}}},{"pages":24,"reward":{"gems":20,"packs":{"rare":2}}},{"pages":28,"reward":{"gems":30,"packs":{"gold":1}}},{"pages":32,"reward":{"gems":40,"packs":{"gold":1}}},{"pages":36,"reward":{"gems":50,"packs":{"gold":2}}},{"pages":40,"reward":{"gems":100,"packs":{"gold":2},"skins":["leg_greenhouse_bee"]}}],"grand_skin":"leg_greenhouse_bee"}',
                   'Greenhouse: unlock level, plots (coins + level), 5 tiers (seed coins, harvests per herbarium page, nectar, petals, visitor chance, pages to open), speed-ups (water / ad / gems / nectar), petal packs, visitors, herbarium milestones (40 = leg_greenhouse_bee, never sold)'),
    # ---- Weekly bot league of the Rating tab (GameCore/LeagueModel.swift, Tests/LeagueTests.swift)
    'league': (J, '{"enabled":true,"group_size":30,"base_ref":45,"ref_min":20,"ref_max":400,"ref_weeks":3,"late_join_min":0.3,"tiers":[{"id":"bronze","promote":10,"demote":0,"bots_above":3,"hi":1.5,"lo":0.05,"top":[{"coins":150,"gems":10},{"coins":100,"gems":6},{"coins":80,"gems":4}],"promo":{"coins":60}},{"id":"silver","promote":7,"demote":5,"bots_above":6,"hi":1.7,"lo":0.05,"top":[{"gems":15,"packs":{"common":1}},{"coins":150,"gems":10},{"coins":120,"gems":6}],"promo":{"coins":100}},{"id":"gold","promote":5,"demote":5,"bots_above":6,"hi":1.9,"lo":0.08,"top":[{"gems":20,"packs":{"rare":1}},{"coins":200,"gems":15},{"coins":150,"gems":10}],"promo":{"coins":150,"packs":{"common":1}}},{"id":"ruby","promote":3,"demote":6,"bots_above":5,"hi":2.0,"lo":0.1,"top":[{"gems":30,"packs":{"rare":1}},{"gems":20,"packs":{"common":1}},{"coins":250,"gems":15}],"promo":{"coins":200,"packs":{"common":1}}},{"id":"diamond","promote":0,"demote":7,"bots_above":6,"hi":2.4,"lo":0.12,"top":[{"gems":40,"packs":{"rare":2}},{"gems":30,"packs":{"rare":1}},{"gems":20,"packs":{"rare":1}}],"promo":{}}]}',
               'Weekly league (Rating tab): 30 seats (player + 29 bots), usual week = mean of the last 3 played weeks (base_ref for newcomers), per tier: promote / demote places, bots_above (bots better than a usual week), hi / lo bot strength x usual week, top-3 and promotion rewards'),
    # ---- Update 1.1 idle nudge (BoardCanvas BoardView, Hint.idle; review round 13): a kill switch and limits
    'idle_hint_enabled': (B, 'true', 'Update 1.1: soft glow on a good move after idle_hint_delay_s without a touch'),
    'idle_hint_max_level': (N, '30', 'Idle nudge only up to this level (never on hard / very hard / boss levels, once per attempt)'),
    'idle_hint_delay_s': (N, '10', 'Seconds without a touch before the idle nudge'),
    # ---- Round 14 balance pass (reports/balance_r14.md, tools/sim_bots.py mercy)
    'boss_mercy_levels': (J, '{"45":1,"325":1,"500":1}',
                          'Boss level -> fails in a row after which the +1 mercy charge is given on every attempt until the boss is beaten (others: boss_mercy_after_fails, once). Round 14: the human-like bot wins 45 / 500 13-18% on the first try, 66-91% with the charge'),
    # ---- Round 14, honest store (GameCore/PassSaleGuard.swift, StoreService.canPurchase)
    'pass_sale_guard': (B, 'true', 'Round 14: the gold track of the season pass is not sold when the last step is out of reach (steps done + days left x keys per day / keys per step < steps); the screen shows the next pass and the honest forecast instead'),
    'lives_full_sale_guard': (B, 'true', 'Round 14: the hour of unlimited lives is not sold while the lives are full (the button is dimmed with a note)'),
    # ---- Round 14, LiveOps stream: daily tasks from a pool, late-game economy, calendar
    'daily_tasks_pool': (J, '{"enabled":true,"count":3,"avoid_repeat":true,"kinds":[{"id":"win_levels","target":5,"weight":10,"group":"levels"},{"id":"earn_stars","target":10,"weight":8,"group":"levels"},{"id":"first_try","target":3,"weight":6,"group":"levels"},{"id":"three_stars","target":1,"weight":4,"group":"levels"},{"id":"hard_level","target":1,"weight":5,"min_level":16,"group":"levels"},{"id":"use_boosters","target":2,"weight":5,"min_level":13},{"id":"museum_task","target":1,"weight":6},{"id":"spin_wheel","target":1,"weight":6},{"id":"daily_puzzle","target":1,"weight":6},{"id":"greenhouse","target":2,"weight":6},{"id":"open_pack","target":1,"weight":4},{"id":"event_play","target":3,"weight":6}],"max_per_group":2,"bonus":{"id":"watch_ad","target":1}}',
                         'Daily tasks: `count` a day from `kinds` by weight (only kinds the player can do today; at most max_per_group of one group; yesterday\'s kinds last), deterministic by date + player. `bonus` = the 4th "watch a video" task: not needed for the chest, hidden for VIP / no ads / no video. enabled=false: the old fixed three'),
    'reward_level_coins_growth': (J, '{"per_100_levels":3,"max":30}', 'Level coins: + per_100_levels x floor(level / 100), at most max (flat, after the very hard x2 / boss mult)'),
    'fame_step_coins': (J, '{"base":50,"per_level":10,"gem_step_per_level":5}', 'Museum Fame plain steps: coin step = base + per_level x level (was 50 + 5 x level), gem step = 5 gems + base + gem_step_per_level x level (was 50 flat)'),
    'museum_wing': (J, '{"levels":50,"room_stars":56}', 'Museum wings past the bundled halls: levels per wing (2 rooms) and stars per room (68 -> 56: 2.24 stars a level, the average player earns about 2)'),
    'events_calendar': (J, '{"pass_in_seasonal_weeks":true}', 'Generated calendar: a 2-week seasonal main event (dig / board / merge) keeps the rotation pass of its pass weeks, so task keys always have a pass within 7 days'),
    # ---- Round 14 kill switch of the update 1.1 "living game" effects (UI/LiveJuice.swift `LiveJuice`)
    'juice_v11': (B, 'true', 'Update 1.1 live effects: reward flights into the HUD, menu hops, the restore wave and the idle nudge. false = all off, rewards are credited at once (reward logic unchanged)'),
}


def load_json():
    with open(JSON_PATH, encoding='utf-8') as f:
        return json.load(f)


def apply_v2(d):
    p = d['parameters']
    for k, (t, v, desc) in V2.items():
        if t == J:
            json.loads(v)   # must parse
        old = p.get(k, {})
        entry = {'defaultValue': {'value': v}, 'valueType': t}
        entry['description'] = old.get('description', desc) if k not in p else old.get('description', desc)
        if k in p and 'description' not in old:
            entry.pop('description')
        p[k] = entry
    # pass / stamps: same sizes as the rolling calendar (EventCalendar.swift): pass 20 steps x 6 tokens,
    # stamps 8 x 4 wins, so a free player can finish them (round-5 review: 30 x 10 and 10 x 10 were out of reach).
    ev = json.loads(p['events_schedule']['defaultValue']['value'])
    for e in ev:
        if e.get('type') == 'pass':
            e.setdefault('params', {}).update({'steps': 20, 'tokens_per_step': 6})
        if e.get('type') == 'stamp':
            e.setdefault('params', {}).update({'stamps': 8, 'wins_per_stamp': 4})
    # races: the fixed 4-6 h UTC windows fell at night in Asia and hid the calendar's long weekend races (round 6)
    ev = [e for e in ev if e.get('type') != 'race']
    p['events_schedule']['defaultValue']['value'] = json.dumps(ev, separators=(',', ':'), ensure_ascii=False)
    return d


def write_json(d):
    with open(JSON_PATH, 'w', encoding='utf-8') as f:
        json.dump(d, f, indent=2, ensure_ascii=False)
        f.write('\n')


def plist_value(t, v):
    if t == N:
        return int(v) if re.fullmatch(r'-?\d+', v) else float(v)
    if t == B:
        return v == 'true'
    return v


def write_plist(d):
    p = d['parameters']
    out = {k: plist_value(p[k]['valueType'], p[k]['defaultValue']['value']) for k in sorted(p)}
    with open(PLIST_PATH, 'wb') as f:
        plistlib.dump(out, f, sort_keys=True)


def swift_literal(s):
    assert '"#' not in s
    return '#"' + s + '"#'


def write_swift(d):
    p = d['parameters']
    lines = ['//', '//  RCFallbacks.swift', '//  GameCore', '//',
             '//  GENERATED by `python3 -I tools/rc_sync.py` from tools/remote_config_defaults.json.',
             '//  Do not edit by hand: change the JSON (or V2 in the script) and rerun. `RCKey.fallback` reads',
             '//  this table first, so the in-code fallbacks always equal RemoteConfigDefaults.plist',
             '//  (except `events_schedule`, whose calendar lives only in the plist / JSON).', '//', '',
             'import Foundation', '', 'enum RCFallbacks {', '    static let values: [String: String] = [']
    for k in sorted(p):
        v = '[]' if k == 'events_schedule' else p[k]['defaultValue']['value']
        lines.append('        "%s": %s,' % (k, swift_literal(v)))
    lines += ['    ]', '}', '']
    with open(SWIFT_PATH, 'w', encoding='utf-8') as f:
        f.write('\n'.join(lines))


def swift_enum_keys():
    with open(SWIFT_ENUM, encoding='utf-8') as f:
        src = f.read()
    body = src.split('enum RCKey', 1)[1].split('var fallback', 1)[0]
    return set(re.findall(r'case \w+ = "([a-z0-9_]+)"', body))


def check():
    d = load_json()
    p = d['parameters']
    ok = True
    with open(PLIST_PATH, 'rb') as f:
        pl = plistlib.load(f)
    if set(pl) != set(p):
        print('plist keys differ:', set(pl) ^ set(p))
        ok = False
    for k in p:
        if k in pl and pl[k] != plist_value(p[k]['valueType'], p[k]['defaultValue']['value']):
            print('plist value differs:', k)
            ok = False
    with open(SWIFT_PATH, encoding='utf-8') as f:
        sw = f.read()
    for k in p:
        v = '[]' if k == 'events_schedule' else p[k]['defaultValue']['value']
        if '"%s": %s,' % (k, swift_literal(v)) not in sw:
            print('swift fallback differs:', k)
            ok = False
    enum = swift_enum_keys()
    if enum != set(p):
        print('RCKey cases vs JSON:', 'missing in enum', sorted(set(p) - enum), 'extra in enum', sorted(enum - set(p)))
        ok = False
    for k, (t, v, _) in V2.items():
        if p[k]['defaultValue']['value'] != v:
            print('V2 not applied:', k)
            ok = False
    print('rc_sync check:', 'OK' if ok else 'MISMATCH', '(%d keys)' % len(p))
    return ok


def main(argv):
    if '--check' in argv:
        sys.exit(0 if check() else 1)
    d = apply_v2(load_json())
    write_json(d)
    write_plist(d)
    write_swift(d)
    print('wrote', JSON_PATH, PLIST_PATH, SWIFT_PATH, '(%d keys)' % len(d['parameters']))


if __name__ == '__main__':
    main(sys.argv[1:])
