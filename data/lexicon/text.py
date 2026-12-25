"""Small text helpers shared by the build steps."""
import re

TOKEN = re.compile(r"[A-Za-z]+(?:['-][A-Za-z]+)*")
STOP = set("""a an the of to in on at by for from with without and or nor but as is are was were be been being am do does did done
has have had having it its this that these those he she they them his her their one ones who whom whose which what when where why how
not no than then so such any all some each every other another same own very more most much many few less least into onto upon over under
out up down off about above below between among through during before after again against if because while until although though can could
may might must shall should will would used use using usually often especially esp etc eg ie cf something someone somebody anything
person thing things kind sort type form make made makes making cause causing caused act action state quality condition process result
part relating pertaining characterized characteristic resembling having found given known called see also you your we our us i me my""".split())


# words that only say how a definition is built: "in a polygonal manner", "synonym of", "the extent to which something is tunable"
FRAME = STOP | set("""manner fashion way ways synonym extent degree able capable again anew back related relate relates concerning concerned regarding belonging
derived formed consisting composed containing contained involving involved used befitting fitting suitable fit instance example property characteristics characterized
characterised features feature like similar resembles resemble respect resulting results tending tendency liable having full lacking free number two both either
present past participle plural forms fact practice study engaged person's one's someone's something's thing's alternative variant spelling rare obsolete archaic
capacity ability power nature kinds sorts types member members especially typically chiefly generally often sometimes specifically""".split())


def tokens(text):
    return [t.lower() for t in TOKEN.findall(text)]


def content_tokens(text):
    return [t for t in tokens(text) if t not in STOP and len(t) > 1]
