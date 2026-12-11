#!/usr/bin/env python3
"""Run IK+ extraction, verification and analysis tools from any working directory."""
import argparse
import runpy
import sys

COMMANDS = {
    'analyze-gui-events': 'diagnostics.analyze_gui_events',
    'check-layout': 'validation.check_layout',
    'check-readmes': 'validation.check_readmes',
    'extract-background-animations': 'scenery.extract_background_animations',
    'extract-ball-masks': 'bonus.extract_ball_masks',
    'extract-bonus-reactions': 'bonus.extract_bonus_reactions',
    'extract-retail-ambient': 'scenery.extract_retail_ambient',
    'extract-retail-bomb': 'bonus.extract_retail_bomb',
    'extract-retail-bonus-sounds': 'audio.extract_retail_bonus_sounds',
    'extract-retail-fight': 'fight.extract_retail_fight',
    'extract-retail-foam': 'scenery.extract_retail_foam',
    'extract-retail-highscores': 'highscore.extract_retail_highscores',
    'extract-retail-music': 'audio.extract_retail_music',
    'extract-retail-periscope-mask': 'scenery.extract_retail_periscope_mask',
    'extract-retail-scenery': 'scenery.extract_retail_scenery',
    'extract-retail-title': 'title.extract_retail_title',
    'extract-retail-water': 'scenery.extract_retail_water',
    'make-ambient-preview': 'scenery.make_ambient_preview',
    'make-bomb-contact-sheet': 'bonus.make_bomb_contact_sheet',
    'make-collision-masks': 'bonus.make_collision_masks',
    'make-fish-pillar-comparison': 'scenery.make_fish_pillar_comparison',
    'make-periscope-comparison': 'scenery.make_periscope_comparison',
    'make-scenery-preview': 'scenery.make_scenery_preview',
    'recover-retail-colors': 'common.recover_retail_colors',
    'test-captures': 'validation.captures',
    'test-maintenance': 'validation.test_maintenance',
    'test-retail-bomb': 'bonus.test_retail_bomb',
    'test-retail-fight': 'fight.test_retail_fight',
    'test-retail-highscores': 'highscore.test_retail_highscores',
    'test-retail-music': 'audio.test_retail_music',
    'test-retail-title': 'title.test_retail_title',
    'validate': 'validation.validate',
    'verify-math': 'bonus.verify_math',
    'verify-retail-collision-buffers': 'bonus.verify_retail_collision_buffers',
}

def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--list", action="store_true", help="list available commands")
    parser.add_argument("command", nargs="?", choices=sorted(COMMANDS))
    parser.add_argument("arguments", nargs=argparse.REMAINDER)
    args = parser.parse_args(argv)
    if args.list:
        print("\n".join(sorted(COMMANDS)))
        return 0
    if args.command is None:
        parser.print_help()
        return 0
    sys.argv = [args.command, *args.arguments]
    runpy.run_module(COMMANDS[args.command], run_name="__main__")
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
