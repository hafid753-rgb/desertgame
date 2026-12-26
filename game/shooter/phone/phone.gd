class_name Phone
## Whether this is the iPhone's game (tools/phone/build.py). On the PC
## `-- phone` plays it the same way: the town in pieces, the phone's picture.
static var on := OS.has_feature("mobile") or OS.get_cmdline_user_args().has("phone")
