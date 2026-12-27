class_name Phone
## Whether this is the phone's game: an iPhone's (tools/phone/build.py), an
## Android's (export preset "Android zombies"). On the PC `-- phone` plays it
## the same way: the town in pieces, the phone's picture; `-- phone lite` as a
## weak phone does (PhoneLite).
static var on := OS.has_feature("mobile") or OS.get_cmdline_user_args().has("phone")
