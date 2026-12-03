"""Shared timing and result names for the scored benchmark profiles."""

SHORT_WINDOW = (15, 60)
STANDARD_WINDOW = (60, 600)
PROFILE_SUFFIXES = {SHORT_WINDOW: "1M", STANDARD_WINDOW: "10M"}


def timed_name(base, warmup, measure):
    suffix = PROFILE_SUFFIXES.get((warmup, measure))
    return f"{base}-{suffix}" if suffix else base


def add_timing_options(parser):
    parser.add_argument("--short", action="store_true", help="Use the -1M profile (15 s warm-up, 60 s measurement).")
    parser.add_argument("--warmup", type=int, help="Override warm-up for a custom profile (default: 60 s).")
    parser.add_argument("--measure", type=int, help="Override measurement for a custom profile (default: 600 s).")


def configure_timing(parser, args):
    if args.short and (args.warmup is not None or args.measure is not None):
        parser.error("Use --short or set --warmup and --measure explicitly.")
    warmup, measure = SHORT_WINDOW if args.short else STANDARD_WINDOW
    if args.warmup is None:
        args.warmup = warmup
    if args.measure is None:
        args.measure = measure
