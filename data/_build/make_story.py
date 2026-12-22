#!/usr/bin/env python3
"""The story of Sunnyside: writes data/story.json. Run from the project root.

Premise: your grandad Walter was the town's odd-jobs man. He left an unfinished notebook of promises.
You work through it page by page; his friends turn out to have been keeping five lanterns for him; and
the zombies in the flowerbeds turn out to be something else entirely.

Step types: meet, job, errand, restore, viewpoint, stamps, plush, finale.  `before` plays when a step
starts and `after` when it is done. Speakers are keys of CAST; "walter" is a page of the notebook.
"""
import json

CAST = {
 "walter": ["Walter's Odd Jobs Book", ""], "nan": ["Nan Rosalind", "doctor_female_old"],
 "mo": ["Mo the Postmaster", "suit_male"], "pat": ["Pat the Grocer", "chef_hat"], "bea": ["Bea the Baker", "chef_female"],
 "penny": ["Penny the Postie", "casual3_female"], "iris": ["Iris the Florist", "kimono_female"], "juniper": ["Juniper", "casual_female"],
 "ike": ["Grandpa Ike", "oldclassy_male"], "harg": ["Mrs. Hargreaves", "oldclassy_female"],
 "jo": ["Captain Jo", "pirate_female"], "nell": ["Nell the Lifeguard", "casual2_female"], "finn": ["Old Finn", "pirate_male"],
 "wren": ["Shipwright Wren", "pirate_female"], "dot": ["Farmer Dot", "cowboy_female"], "mabel": ["Gran Mabel", "oldclassy_female"],
 "hank": ["Farmer Hank", "cowboy_hair"], "lars": ["Lumberjack Lars", "cowboy_male"], "ruth": ["Foreman Ruth", "worker_female"],
 "mags": ["Cook Mags", "chef_female"], "sal": ["Sal", "worker_male"], "kit": ["Carpenter Kit", "worker_female"],
 "ava": ["Pilot Ava", "suit_female"], "lou": ["Cook Lou", "chef_male"], "gerald": ["Gerald (a zombie)", "zombie_male"],
}
STEPS = []
def step(ch, id, type, title, before=(), after=(), coins=0, xp=0, **k):
    d = {"id": id, "chapter": ch, "type": type, "title": title, "before": [list(l) for l in before], "after": [list(l) for l in after], "coins": coins, "xp": xp}
    d.update(k); STEPS.append(d)

# ------------------------------------------------------------------ 1. Maple Square
step(1, "c1_mo", "meet", "Say hello to Mo at the post office", who="mo", spot="post_office", district="square", coins=60, xp=10, before=[
 ("nan", "Hello, my darling. By the time you read this you'll be parked outside your grandad's old garage. The Ladybug pulls to the left. So did he."),
 ("nan", "You'll find Walter's Odd Jobs Book in the glovebox. He never left the house without it. He never finished it, either."),
 ("nan", "He told half of Sunnyside he'd \"get to it Tuesday\". Then he was gone, and the town got quiet, and nobody liked to ask anybody for anything."),
 ("nan", "Do a page or two, would you? For him. I'll come down when my knees and the trains agree. All my love, Nan."),
 ("walter", "THINGS I SAID I'D DO.\n1. Parcels for Mo (he worries).\n2. The fountain.\n3. Everything else."),
], after=[
 ("mo", "That's Walter's car. That's Walter's car! And you've got his... no, you've got better eyebrows. Hello!"),
 ("mo", "He was going to help me with the parcels. Tuesday, he said. I've been very patient. It's been six years of Tuesdays."),
])
step(1, "c1_parcel", "job", "Do a parcel delivery for Mo", job="parcel", coins=70, xp=15, before=[
 ("mo", "One little delivery and we'll call it square. Look for the glowing parcel pin, drive into it and off you go."),
], after=[
 ("mo", "Delivered! On the right day! Do you know, I'd forgotten what that felt like. Tick it off, tick it off, let me watch."),
])
step(1, "c1_fountain", "restore", "Restore the Plaza Fountain", site="square_fountain", coins=40, xp=15, before=[
 ("walter", "THE FOUNTAIN. Blocked since the Great Duck Incident. Needs a scrub, a new washer and somebody who can keep a straight face near ducks."),
 ("mo", "Tap Town and you can put your coins towards it. We'd have done it ourselves, only everyone was waiting for somebody else to go first."),
], after=[
 ("pat", "Is that... water? Going UP? I heard it from my shop! Well, I heard Mo screaming, and then I heard water."),
 ("pat", "There used to be lanterns round this fountain, you know. Five big ones. Lantern Night. The whole town came. I haven't thought about that in years."),
 ("walter", "Lantern Night. Must talk to R. about the lanterns. MUST. (Underlined three times, then a drawing of a duck.)"),
])
step(1, "c1_pat", "errand", "Give Pat the Grocer a hand", errand="stock_shop", coins=30, xp=10, before=[
 ("pat", "While you're here, love... Walter always stacked my deliveries. My back is making a noise like a gate. Come and find me outside the shop."),
], after=[
 ("pat", "Neat corners. Labels facing out. You've got his hands. Take an apple. Take four."),
])
step(1, "c1_flour", "errand", "Carry flour for Bea the Baker", errand="bakery_flour", coins=60, xp=10, before=[
 ("walter", "BEA. Flour sacks. Payment: one (1) cinnamon roll. DO NOT ACCEPT TWO. Accepted two. Worth it."),
], after=[
 ("bea", "That's the last sack I own. If I bake with it and nobody comes, that's that. If I bake with it and somebody does come..."),
 ("bea", "Oh, blow it. Help me get the ovens lit and I'll bake the lot."),
])
step(1, "c1_bakery", "restore", "Restore the Sunny Bakery", site="square_bakery", coins=60, xp=20, before=[
 ("bea", "Walter drew me a plan for the new ovens on a napkin. It's mostly jam now, but I can read it if I squint."),
], after=[
 ("bea", "There's a QUEUE. There's a queue and it goes past the lamp post and I know every single person in it and I'd forgotten half their names!"),
 ("bea", "Two cinnamon rolls. Don't you dare argue. He never did."),
])
step(1, "c1_van", "errand", "Load the post van with Mo", errand="post_sort", coins=30, xp=10, gift="post_van", before=[
 ("mo", "People are sending things again! Cakes, mostly. To people across the road. I'm not complaining. I am a bit overwhelmed."),
], after=[
 ("mo", "Walter fixed up this old van for me and I've never dared drive it. Too much gearstick. You have it. It's in your garage now."),
])
step(1, "c1_penny", "errand", "Walk Penny's post round", errand="mail_round", coins=30, xp=10, before=[
 ("penny", "I twisted my ankle running from a goose. It was a very small goose. Please don't tell anyone it was a small goose."),
], after=[
 ("penny", "Four doors, four hellos? Goodness. That street hasn't said four hellos since I've had it."),
])
step(1, "c1_iris", "errand", "Deliver bouquets for Iris", errand="flower_round", coins=30, xp=10, before=[
 ("walter", "IRIS. Three bouquets, three doorsteps. Knock and run. She likes it to be a mystery. (It is never a mystery. It is always me.)"),
], after=[
 ("iris", "Did they smile? They smiled. I sent one to somebody I fell out with over a hedge. I think it's time the hedge was forgiven."),
])
step(1, "c1_view", "viewpoint", "Take a photo from a scenic viewpoint", coins=40, xp=10, before=[
 ("walter", "Took R. up to the viewpoint. Ran out of film. Told her I'd come back Tuesday with more. Note to self: BUY FILM."),
 ("nan", "He never did buy film. Take one for us, would you, darling? Look for the camera ring."),
], after=[
 ("nan", "Oh, it's come through on my telephone. Look at it. Is that the fountain going? ...I'll just be a minute. There's something in my eye. It's Sunnyside."),
])
step(1, "c1_taxi", "job", "Give somebody a taxi ride", job="taxi", coins=50, xp=15, before=[
 ("walter", "Lifts. Anyone who asks. Anyone who doesn't ask but is carrying a lampshade."),
], after=[
 ("mo", "Word's got round there's a car that'll take you places. Mrs. Hargreaves has already asked if you do funerals. She doesn't have one in mind. She likes to plan."),
])
step(1, "c1_juniper", "errand", "Load Juniper's apple truck", errand="market_produce", coins=40, xp=10, before=[
 ("juniper", "First market in ages and I sold out of EVERYTHING. Can you help me load up? I'd ask the truck but it's a truck."),
], after=[
 ("juniper", "Walter carved my very first market sign. It says APPELS. I've never had the heart. It's sort of the brand now."),
])
step(1, "c1_ike", "errand", "Chop firewood for Grandpa Ike", errand="square_firewood", coins=40, xp=15, before=[
 ("ike", "You're Walter's. Good. Sit. No, don't sit, I need firewood. Do that, then sit, and I'll tell you about the lanterns."),
], after=[
 ("ike", "Lantern Night. Five glass lanterns, one from each corner of town, all lit at once. You could see us from the sea. Boats used to wave."),
 ("ike", "Then one year a storm cracked all five. Walter said he'd mend them. Took them away in a wheelbarrow. We never had another Lantern Night."),
 ("ike", "I asked him about it once. He just smiled and said, \"They're not lost, Ike. They're visiting.\" Daft old sausage."),
])
step(1, "c1_defend", "errand", "Keep the zombies off Mrs. Hargreaves' cookies", errand="defend_square", coins=60, xp=20, before=[
 ("harg", "You there! There are ZOMBIES in my begonias. They come every year around now, moaning, and they are after my cookies. I have a foam blaster and I am not afraid to lend it."),
], after=[
 ("harg", "Splendid. One of them dropped this. It's a bit of paper. It says, \"Enter stage left, shambling.\" I expect it's a curse."),
 ("walter", "Mrs. H's garden. Heard singing in the begonias again. Quite good, actually. Bit flat on the high notes. INVESTIGATE."),
])
step(1, "c1_clock", "restore", "Restore the Town Clock Tower", site="square_clocktower", coins=120, xp=25, lantern="amber", before=[
 ("walter", "CLOCK TOWER. Stopped at ten to four. Left it that way a while, because ten to four is nearly cake. There's something in there I need to give back. Third shelf, behind the cuckoo."),
], after=[
 ("mo", "It's ticking! It's TICKING! I'm late! I'm late for everything! It's wonderful!"),
 ("mo", "There was a box behind the cuckoo. It's got a tag on. \"For Maple Square. Mended. Sorry it's late. W.\""),
])
step(1, "c1_end", "mansion", "Go and see the old house on Harbor Road", stages=1, chapter_end=True, level=3, coins=150, before=[
 ("ike", "One lantern. Then there'll be four more. Harbor, farms, ironworks, airfield. The old sausage hid them with his friends."),
 ("ike", "Listen. The big old house on Harbor Road. That was your nan's, when she was small. Walter always meant to build it back up for her."),
 ("ike", "Well. We've been talking, the lot of us. Go and have a look."),
], after=[
 ("bea", "SURPRISE! It's only a floor. But it's a good floor. We all did a corner."),
 ("pat", "You sorted us out. So we thought we'd make a start on Walter's biggest job. He'd have hated us touching his tools."),
 ("nan", "Mo rang me. He held the telephone up so I could hear the hammering. I think I'd better come down, don't you?"),
])

# ------------------------------------------------------------------ 2. Seaside Harbor
step(2, "c2_jo", "meet", "Meet Captain Jo down at the harbor", who="jo", spot="beach", district="harbor", coins=100, xp=10, before=[
 ("walter", "HARBOR. Jo, Finn, Nell, Wren. Bring biscuits. Do not let Finn start the story about the squid before four o'clock or you will miss tea."),
], after=[
 ("jo", "Ahoy! You're the one who got the clock going. We could hear it bong from here. Scared a gull clean off my hat."),
 ("jo", "We've no boats out. Haven't had since the lighthouse lamp went. You can't ask folk to sail home to the dark."),
])
step(2, "c2_fish", "errand", "Load Captain Jo's fish crates", errand="harbor_load", coins=80, xp=15, before=[
 ("jo", "First catch in a year and it was all sardines. All of it. We're calling it a sardine festival. Help me load?"),
], after=[
 ("jo", "Walter used to say a harbor's just a car park for people who are coming back. He wasn't a poet. But he had moments."),
])
step(2, "c2_luggage", "errand", "Carry the suitcases for a new arrival", errand="harbor_luggage", coins=80, xp=20, before=[
 ("jo", "Taxi's just been. Somebody's left four suitcases on the curb and she's telling the driver about her knees. Friend of yours?"),
], after=[
 ("nan", "There you are! Let me look at you. You've got jam on your chin and grease on your sleeve. Oh, you ARE his."),
 ("nan", "I haven't stood on this street since we shut up the house. It used to feel so sad. Now it mostly smells of sardines."),
 ("nan", "I'll stay with Jo while you work. She snores like a tugboat, but so do I. Off you go, darling. Next page."),
])
step(2, "c2_pier", "restore", "Restore the Fishing Pier", site="harbor_pier", coins=120, xp=20, before=[
 ("finn", "Forty planks, that pier had. I counted 'em every morning. There's eleven now. I still count 'em. Doesn't take long."),
], after=[
 ("finn", "Forty-ONE! He's put an extra one in! ...No. No, there it is, look. Somebody's scratched on it. \"W + R\". That's an old one. That's been in the shed, waiting."),
 ("nan", "He told me the storm took that plank. The fibber."),
])
step(2, "c2_bait", "errand", "Carry Old Finn's bait buckets", errand="harbor_bait", coins=80, xp=15, before=[
 ("finn", "Now I've a pier, I need bait. Now I need bait, I need knees. Did I tell you about the squid?"),
], after=[
 ("finn", "And THAT is why I don't wear yellow. Anyway! Good lifting."),
])
step(2, "c2_ducks", "errand", "Round up Nell's ducklings", errand="duck_roundup", coins=80, xp=15, before=[
 ("nell", "I'm a lifeguard. I've saved nine people and a paddleboard. I cannot save five ducklings. They keep splitting up. It's tactical."),
], after=[
 ("nell", "They've named you. I can tell. You're \"The Big Slow One\". It's an honour, honestly. I'm still \"Bread\"."),
])
step(2, "c2_icecream", "job", "Do an ice cream round", job="icecream", vehicle="scoops", gift_before="scoops", coins=120, xp=20, before=[
 ("walter", "SCOOPS. Bought an ice cream van. Did not tell R. Hid it behind the kiosk. Told R. there was a noise behind the kiosk. R. has questions."),
 ("nan", "I KNEW it. I could hear the jingle! Every summer! He said it was the wind! Well, go on. It's yours. Take it round before I climb in."),
], after=[
 ("nan", "I had a ninety-nine with two flakes, and I'm not even sorry. Thirty years I've been owed that."),
])
step(2, "c2_kiosk", "restore", "Restore the Ice Cream Kiosk", site="harbor_icecream", coins=150, xp=20, before=[
 ("nell", "If Scoops is back on the road, it needs somewhere to go home to. Kiosks are like that. Very lonely, a kiosk on its own."),
], after=[
 ("nell", "Thirty-one flavours! One of them is sardine. Captain Jo insisted. Nobody's been brave enough. You could be brave enough."),
])
step(2, "c2_patrol", "job", "Drive a neighborhood patrol", job="patrol", vehicle="patrol_car", gift_before="patrol_car", coins=120, xp=20, before=[
 ("jo", "The harbor constable retired to grow marrows. He left his car. Somebody ought to drive round and be friendly at people. You've the face for it."),
], after=[
 ("jo", "Three folk helped, no arrests, one marrow. That's the best week of policing we've ever had."),
])
step(2, "c2_wren", "errand", "Fell timber for Wren's boat", errand="harbor_boatwood", coins=220, xp=20, before=[
 ("wren", "I'm building a rowing boat. I've been building it for two years. I keep stopping because I don't know who it's for."),
], after=[
 ("wren", "I know who it's for now. It's a two-seater. Your nan used to row out with Walter to see the lanterns from the water. I'm calling it the Tuesday."),
])
step(2, "c2_defend", "errand", "Hold Captain Jo's cottage", errand="defend_harbor", coins=280, xp=25, before=[
 ("jo", "Seaweed zombies on the slipway! And one of 'em's doing... jazz hands? Is that a threat? It FEELS like a threat."),
], after=[
 ("jo", "They dropped a hat. A nice one. Feather in it. There's a label sewn in: \"PROPERTY OF WARDROBE\". Who's Wardrobe? Is he their leader?"),
 ("nan", "How very odd. I used to have a hat just like that."),
])
step(2, "c2_lighthouse", "restore", "Restore the Old Lighthouse", site="harbor_lighthouse", coins=200, xp=30, lantern="blue", before=[
 ("walter", "LIGHTHOUSE. The lamp is fine. It was always fine. It's the bulb. I have the bulb. It is in my other coat."),
 ("nan", "I've got his other coat, darling. I've been wearing it all week. Hang on... oh, for goodness' sake, Walter."),
], after=[
 ("finn", "She's lit! LOOK at her! There's a boat out there and it's turning round! It's coming HOME!"),
 ("jo", "There was a box up by the lamp. \"For the Harbor. Mended. I wanted somebody to have to climb up and see the view. W.\""),
])
step(2, "c2_end", "mansion", "Bring Nan to the old house", stages=2, chapter_end=True, level=6, coins=250, before=[
 ("nan", "Two lanterns. He wasn't losing them, was he? He was... leaving them. Like breadcrumbs. Take me up to the house, darling. I think I'm ready."),
], after=[
 ("wren", "We'd some timber going spare. Boat timber, so if the sea ever comes up Harbor Road you'll be laughing."),
 ("nan", "That's the kitchen. That's the kitchen, there! I got my head stuck in the banisters just THERE. Oh, it's coming back. All of it's coming back."),
])

# ------------------------------------------------------------------ 3. Clover Farms
step(3, "c3_dot", "meet", "Drive out to Farmer Dot at Clover Farms", who="dot", spot="farm", district="farms", coins=150, xp=10, before=[
 ("walter", "FARMS. Dot will say she does not need help. Dot is lying. Bring gloves. Mabel will try to feed you. LET HER."),
], after=[
 ("dot", "I don't need any help."),
 ("dot", "..."),
 ("dot", "The barn roof's off, the hay's getting wet, the hens have unionised and I've been awake since March. Have you got gloves?"),
])
step(3, "c3_hay", "errand", "Get Dot's hay in before the rain", errand="farm_hay", coins=200, xp=20, before=[
 ("dot", "It rained on Tuesday. Walter always said Tuesday. I got so used to being cross with him about it, I kept some hay out for him."),
], after=[
 ("dot", "All in and dry. Right. That's... that's a weight off. Thanks. I don't say that a lot. I'm not going to say it again."),
])
step(3, "c3_barn", "restore", "Restore the Big Red Barn", site="farms_barn", coins=200, xp=25, before=[
 ("mabel", "Dot's great-grandad painted that barn red because it was the only colour the shop had left. Now it's Heritage."),
], after=[
 ("dot", "You could see that barn from the train when I was little. It meant you were nearly home. Look. You can see it again."),
])
step(3, "c3_hens", "errand", "Catch Gran Mabel's hens", errand="hen_roundup", coins=120, xp=20, before=[
 ("mabel", "My girls have gone walkabout! Henrietta's the ringleader. If she looks you in the eye, don't blink."),
], after=[
 ("mabel", "You blinked, didn't you? Never mind. Sit down. Eat this. And this. You're nothing but elbows."),
])
step(3, "c3_tractor", "job", "Do a farm run", job="farm", vehicle="old_red_tractor", gift_before="old_red_tractor", coins=200, xp=25, before=[
 ("walter", "Hank's tractor. Borrowed it. In 1987."),
 ("hank", "That's MY tractor! He said it was at the menders! ...It's got new seats. It's got a cup holder. Oh, Walter. You keep it. I'd only spill something."),
], after=[
 ("hank", "First load to market in three years. I waved at the scarecrow. I think he waved back. I may need a lie down."),
])
step(3, "c3_piglets", "errand", "Wrangle Hank's piglets", errand="piglet_roundup", coins=120, xp=20, before=[
 ("hank", "I left the gate open because I was waving at the scarecrow. Four piglets. Very fast. Very smug."),
], after=[
 ("hank", "All four! The little one's called Gravy. I know. I KNOW. I named him before I got attached."),
])
step(3, "c3_veg", "errand", "Load the veggie pickup", errand="farm_veg", coins=120, xp=20, before=[
 ("hank", "Bea wants carrots, Pat wants leeks and Captain Jo wants anything that isn't a sardine. We've got ORDERS!"),
], after=[
 ("hank", "Used to be all these places didn't talk. Now I can't get off the phone. It's lovely. My ear's gone numb."),
])
step(3, "c3_tow", "job", "Tow a broken-down car", job="tow", vehicle="hook_tow", gift_before="hook_tow", coins=220, xp=25, before=[
 ("dot", "There's a tow truck in my back field with a tree growing through where a tree shouldn't. Walter's. The tree's out now. Truck runs. Somebody's broken down already, funnily enough."),
], after=[
 ("dot", "He left the keys under the seat with a note. \"For whoever comes next. Mind the clutch.\" He was so sure somebody would."),
])
step(3, "c3_plush", "plush", "Find 3 hidden Squishies", count=3, coins=200, xp=20, before=[
 ("mabel", "I sew little Squishies for the children. Walter used to hide them all over town. Said a place needs a few secrets in it. Listen for a squeak!"),
], after=[
 ("mabel", "You found some! There's fifty altogether. He never told me where. I like that there's still a bit of him out there, up to no good."),
])
step(3, "c3_lars", "errand", "Fell fence posts for Lars", errand="farm_lumber", coins=420, xp=20, before=[
 ("lars", "Storm took my fence. I am large and I love trees, so when I chop one I have to apologise first. It slows me down. Can you help?"),
], after=[
 ("lars", "Did you say sorry to them? You did. I heard you. You are a good person."),
])
step(3, "c3_pond", "restore", "Restore the Duck Pond", site="farms_pond", coins=520, xp=25, before=[
 ("walter", "POND. The ducks from the fountain came from here. They walked. TWO MILES. I respect them and I fear them."),
], after=[
 ("mabel", "There they go, look, back where they belong. It's a grand thing, isn't it? Somewhere to waddle home to."),
])
step(3, "c3_defend", "errand", "Protect Dot's farmhouse", errand="defend_farm", coins=520, xp=25, before=[
 ("dot", "Zombies in the wheat. They're moving in a LINE. They're... are they doing a kick-step? Why are they in TIME?"),
], after=[
 ("dot", "One of 'em said \"sorry\" when I got him with the hose. Zombies don't say sorry. My brother-in-law doesn't say sorry."),
 ("mabel", "They left some paper in the hedge. It's sheet music. \"Dawn of the Bread. A Musical in Two Acts.\" Well, that explains the cookies."),
])
step(3, "c3_windmill", "restore", "Restore the Windmill", site="farms_windmill", coins=300, xp=30, lantern="green", before=[
 ("walter", "WINDMILL. Sails are stuck. It only needs a push. Most things only need a push. Went up to push it. Sat and looked at the view instead. Tuesday."),
], after=[
 ("dot", "It's turning. Listen to it. I used to fall asleep to that. I haven't... I haven't slept right since it stopped. I thought it was the hens."),
 ("dot", "Box in the rafters. \"For the Farms. Mended. Dot, you are allowed to ask. W.\" ...Give me a minute. It's the hay. I've got hay fever."),
])
step(3, "c3_end", "mansion", "See what Dot's been up to on Harbor Road", stages=2, chapter_end=True, level=9, coins=400, before=[
 ("dot", "I asked for help! With your nan's house! Out loud! Forty people came! Did you know you can just DO that?"),
], after=[
 ("dot", "Walls. Windows. Lars apologised to every single plank, so it took a while."),
 ("nan", "I've a front door. I've a front door, and I've nowhere to put my umbrella. Isn't that a wonderful problem to have?"),
])

# ------------------------------------------------------------------ 4. Ironworks Quarry
step(4, "c4_ruth", "meet", "Report to Foreman Ruth at the Ironworks", who="ruth", spot="construction", district="works", coins=200, xp=10, before=[
 ("walter", "IRONWORKS. Ruth runs it like a ship. Hard hat on. Do NOT touch the red button. (Touched the red button. It plays a tune.)"),
], after=[
 ("ruth", "You're early. I like early. Hat. Gloves. That's the red button, we don't touch the red button."),
 ("ruth", "Half this place has been dark since we lost the night shift. Good crew. Loud crew. One day the late bus stopped running, and they couldn't get in. We never even had a goodbye do."),
])
step(4, "c4_crates", "errand", "Load the parts truck", errand="works_crates", coins=150, xp=25, before=[
 ("ruth", "These parts have been waiting for a truck since autumn. I've started saying good morning to them. Shift 'em before I name them."),
], after=[
 ("ruth", "Tidy work. Your grandad loaded trucks like he was tucking them in. Drove me up the wall. Never once had a breakage."),
])
step(4, "c4_haul", "job", "Deliver building supplies", job="haul", vehicle="flatbed", gift_before="flatbed", coins=400, xp=30, before=[
 ("ruth", "Walter's flatbed's in bay three. He won it off me at dominoes. I let him win. Don't you DARE write that in the book."),
], after=[
 ("walter", "Won a flatbed off Ruth at dominoes!! She let me win. Must never let on that I know."),
])
step(4, "c4_warehouse", "restore", "Restore the Warehouse", site="works_warehouse", coins=300, xp=25, before=[
 ("sal", "Big empty building's the saddest thing there is. All echo. I went in there to sing once and I made myself cry."),
], after=[
 ("sal", "It's full! It's so full there's no echo at all! I had to come outside to sing about it!"),
])
step(4, "c4_tools", "errand", "Tidy Sal's toolboxes", errand="works_toolbox", coins=150, xp=25, before=[
 ("sal", "I had a system for the toolboxes. The system was \"over there\". Ruth says that isn't a system."),
], after=[
 ("sal", "There was one here that's Walter's. It's got a sandwich in it. I'm not opening that. We'll bury it with honours."),
])
step(4, "c4_fire", "job", "Answer a fire call", job="fire", vehicle="fire_engine", gift_before="fire_engine", coins=280, xp=30, before=[
 ("mags", "I may have left the soup on. In my defence, it's never done that before. The engine's round the back! The keys are in the soup! No, they aren't. They're in the ignition!"),
], after=[
 ("mags", "Out! And do you know, the soup's better? Smoky. I'm putting it on the menu. Catastrophe Soup."),
])
step(4, "c4_lunch", "errand", "Deliver Mags's lunches", errand="works_lunch", coins=160, xp=25, before=[
 ("mags", "Four lunchboxes, four hungry crews. If a crew's hungry they get sad, and if they get sad they get wobbly, and we've got cranes."),
], after=[
 ("mags", "They sent the boxes back with thank-you notes in. One's just a drawing of a sausage with a halo. I'm framing it."),
])
step(4, "c4_kit", "errand", "Cut scaffold timber with Kit", errand="works_scaffold", coins=750, xp=25, before=[
 ("kit", "The saw's bust, the sawmill's shut, and I promised your nan an upstairs. I don't break promises. Got an arm on you?"),
], after=[
 ("kit", "That'll hold up a house. That'll hold up YOUR house. Get the sawmill going and I'll do the rest standing on my head."),
])
step(4, "c4_sawmill", "restore", "Restore the Sawmill", site="works_sawmill", coins=550, xp=25, before=[
 ("walter", "SAWMILL. Needs a belt. My belt fits. Trousers did not survive the experiment. Ruth has a photograph."),
], after=[
 ("ruth", "Purring like a cat. And yes, I've got the photograph. It's in my locker. It gets me through the winters."),
])
step(4, "c4_bus", "job", "Drive the late bus", job="bus", vehicle="green_minibus", gift_before="green_minibus", coins=450, xp=30, before=[
 ("ruth", "The late bus. It's been sat in the depot since the route got cut. If somebody ran it, just the once... I'd like to think of it running."),
], after=[
 ("ruth", "There were people at every stop. At this hour! And at the last one, there were... I couldn't quite see. A whole crowd. Swaying. They looked ever so pleased."),
])
step(4, "c4_defend", "errand", "Guard the site office", errand="defend_works", coins=750, xp=30, before=[
 ("ruth", "They got off the BUS! Zombies! In our hard hats! With our NAME BADGES on! Get to the office!"),
], after=[
 ("gerald", "Hhhhuuurrrr... excuse me. Sorry. Could we stop for a second? Only you've got me right in the monologue."),
 ("ruth", "...Gerald? Gerald from NIGHTS?"),
 ("gerald", "Hello, Ruth! Yes! It's us! The Night Shift! We've been trying to rehearse. Every time we find a nice lawn, somebody shoots us with foam."),
 ("gerald", "\"Dawn of the Bread\". It's our musical. Zombies who only want cookies. It was meant to be for Lantern Night. Nobody ever told us it was cancelled."),
 ("ruth", "That was SIX YEARS ago, Gerald."),
 ("gerald", "We did think the run-up was quite long."),
])
step(4, "c4_garage", "restore", "Restore the Repair Garage", site="works_garage", coins=350, xp=30, lantern="red", before=[
 ("gerald", "Walter knew it was us, you know. He used to watch from the hedge. He'd leave us biscuits. He built our whole set. It's in the old repair garage, if the roof's held."),
], after=[
 ("gerald", "Oh, it's all here. The big cardboard loaf! The moon on a string! And there's a box up in the moon."),
 ("ruth", "\"For the Ironworks. Mended. The show must go on. Somebody TELL them. W.\" That's what he wanted you to investigate. The daft, lovely man."),
])
step(4, "c4_end", "mansion", "Meet everyone at the house on Harbor Road", stages=2, chapter_end=True, level=12, coins=600, before=[
 ("ruth", "The night shift asked what they could do to say sorry about the begonias. I said, can you lift? They said they'd been carrying a six-foot loaf about for six years."),
], after=[
 ("kit", "One upstairs, as promised. Zombies are BRILLIANT at scaffolding. No fear at all. Very moany, mind."),
 ("nan", "You can see the sea from my old bedroom. And I can see all of you, down there, waving. I'm going to stand here a while, if nobody minds."),
])

# ------------------------------------------------------------------ 5. Skyfield Airfield
step(5, "c5_ava", "meet", "Meet Pilot Ava at the airfield", who="ava", spot="parking", district="airfield", coins=300, xp=10, before=[
 ("walter", "AIRFIELD. The last one. Ava has never forgiven me for the thing with the windsock. I have never forgiven the windsock."),
], after=[
 ("ava", "So you're the one waking everybody up. From up there I used to see five dark patches. Now there's one. It's us."),
 ("ava", "I flew people out of here for years. Everyone was always leaving. I'd really like, just once, to fly them in."),
])
step(5, "c5_bags", "errand", "Load the luggage truck", errand="air_bags", coins=220, xp=25, before=[
 ("ava", "People have heard about Lantern Night. They're coming BACK. Cousins, old neighbours, a man with a tuba. There's rather a lot of luggage."),
], after=[
 ("ava", "Arrivals. All of it, arrivals! I had to go and find the sign. It still had the wrapping on."),
])
step(5, "c5_pancakes", "errand", "Stack Lou's pancake supplies", errand="air_diner", coins=420, xp=25, before=[
 ("lou", "Two hundred for breakfast! I've not cooked for two hundred since the tuba player's wedding. Help me stack the batter before I faint into it."),
], after=[
 ("lou", "Pancakes for two hundred, and Mags is bringing Catastrophe Soup. I don't know who's going to win. Not our insides."),
])
step(5, "c5_hangar", "restore", "Restore the Big Hangar", site="air_hangar", coins=1300, xp=30, before=[
 ("gerald", "Sorry to bother you. We need somewhere to rehearse indoors. Barry's allergic to begonias. It turns out that's what the moaning was."),
], after=[
 ("gerald", "The acoustics! Did you hear that \"hhhuuurr\"? It had LAYERS!"),
])
step(5, "c5_race", "job", "Drive a scenic cruise round the loop", job="cruise", vehicle="rally_mini", gift_before="rally_mini", coins=1100, xp=30, before=[
 ("walter", "Raced Ava round the loop. Lost. Raced her again. Lost. Had a lovely time. If you are reading this, please beat Ava. Rally car is in the shed."),
], after=[
 ("ava", "You beat my time. Right. Well. I'm not cross. I'm going to go and stand near the windsock for a bit."),
])
step(5, "c5_lights", "restore", "Restore the Runway Lights", site="air_lights", coins=1300, xp=30, before=[
 ("ava", "They can't land in the dark, and there's a whole planeful due tonight. Walter rewired half of it. The other half says TUESDAY on the fusebox."),
], after=[
 ("ava", "Look at that. Every one of them lit. They're coming in now. That's the choir, that's the twins, and that's... good grief, that IS a tuba."),
])
step(5, "c5_defend", "errand", "Dress rehearsal: \"defend\" the hangar office", errand="defend_airfield", coins=900, xp=35, before=[
 ("gerald", "It's the dress rehearsal! We need somebody to do the stage combat. You come highly recommended. You've shot all of us, some of us twice."),
 ("ava", "I've got a foam bazooka. Don't ask me why I've got a foam bazooka."),
], after=[
 ("gerald", "And... SCENE! Oh, that was marvellous! I really believed I'd been foamed! Barry's cried off his eyebrows!"),
])
step(5, "c5_tower", "restore", "Restore the Control Tower", site="air_tower", coins=500, xp=35, lantern="violet", before=[
 ("walter", "Control tower. Highest place in town. Last lantern goes here. If I have done this right, whoever finds it will have met absolutely everybody on the way up."),
], after=[
 ("ava", "There's a box on the radio desk. \"For the Airfield. Mended.\" And there's another one under it. It's just got your nan's name on."),
 ("nan", "Not yet, darling. I'll open that one when they're all lit. Let's do this properly."),
])
step(5, "c5_house", "mansion", "One last thing at the house on Harbor Road", stages=2, coins=600, before=[
 ("mo", "Now, don't be cross, but nobody in town's at home. We're all up at your nan's. All of us. There's just the roof to go."),
], after=[
 ("ike", "Roof's on. Scaffolding's down. Six years of Tuesdays, and we did it on a Tuesday. I checked."),
 ("nan", "It's home. It's got everybody's fingerprints on it. It never had that before. It was only ever a big house before."),
 ("nan", "It's getting dark. I think it's time, don't you?"),
])
step(5, "c5_finale", "finale", "Drive to the fountain for Lantern Night", chapter_end=True, level=13, coins=2000, before=[
 ("mo", "Everyone to the fountain! Bring a coat! Bring a chair! Bring a cookie for the zombies!"),
], after=[])

END = [
 ("ike", "Amber for the Square. Blue for the Harbor. Green for the Farms. Red for the Ironworks. Violet for the sky."),
 ("jo", "The boats can see us. Listen. They're sounding their horns."),
 ("gerald", "Ahem. Hhhhuuurrrr! (That's the overture.)"),
 ("harg", "I DIRECTED this show, six years ago. I'd quite forgotten. Barry! PROJECT! And somebody pass that young man a cookie."),
 ("nan", "I'll open mine now. It's a page. It's the last page of the book. He'd torn it out."),
 ("walter", "Rosie. If they've given you this, then every job in the book is done, and I didn't do a single one of them. That was the trick of it."),
 ("walter", "I could have mended those lanterns in a week. But a finished list is only paper. An unfinished one is a reason to knock on a door."),
 ("walter", "So I left a job with everyone I love, and hoped somebody would come along and need them all. Is it a nice night? I bet it's a nice night. Save me a dance. Tuesday. W."),
 ("nan", "It IS a nice night, you silly man."),
 ("nan", "And you. You came for a page or two. Look at them all. You did that. You just kept turning up."),
 ("nan", "There's a new book on the bench in the garage, darling. It's got nothing in it yet. I expect somebody'll knock."),
]

CHAPTERS = [
 {"n": 1, "title": "The Odd Jobs Book", "place": "Maple Square", "lantern": "amber", "blurb": "Your grandad's old notebook, a dry fountain, and six years of Tuesdays."},
 {"n": 2, "title": "Salt and Suitcases", "place": "Seaside Harbor", "lantern": "blue", "blurb": "The lighthouse is dark, the sardines are plentiful, and somebody's come home."},
 {"n": 3, "title": "Allowed to Ask", "place": "Clover Farms", "lantern": "green", "blurb": "Dot doesn't need any help. Dot needs quite a lot of help."},
 {"n": 4, "title": "The Night Shift", "place": "Ironworks Quarry", "lantern": "red", "blurb": "The late bus runs again, and the zombies would like a word."},
 {"n": 5, "title": "Lantern Night", "place": "Skyfield Airfield", "lantern": "violet", "blurb": "Everyone's coming back. There's a tuba."},
]
# What the rest of the town says when you do the jobs that aren't on the main path.
THANKS = {
 "square_park": ["ike", "Sat under the maple at lunch. A child asked what I was doing. I said \"nothing\". First time in years I've meant it nicely."],
 "square_cafe": ["iris", "The cafe's open! The hedge woman bought me a cocoa. We're doing Thursdays now."],
 "square_market": ["juniper", "A whole market! And right in the middle, in gold paint: APPELS. I'm so proud I could pop."],
 "harbor_beachhuts": ["nell", "Every hut's a different colour. I've been told the lifeguard gets first pick. I've picked them all."],
 "harbor_boats": ["wren", "They're all afloat! Even the one I built backwards. ESPECIALLY the one I built backwards."],
 "harbor_promenade": ["nan", "Walter and I used to walk the prom every evening. I did it tonight. I didn't feel on my own at all."],
 "farms_orchard": ["lars", "I told the apple trees they were safe from me. They did a big blossom. I think it was relief."],
 "farms_stand": ["mabel", "The honesty box has more in it than I charged. That's people for you. When you let them."],
 "farms_greenhouse": ["hank", "Tomatoes all year round! I've been in there all day. It's not for the tomatoes. It's just so warm."],
 "works_bridge": ["kit", "The big crane's lifting! First thing we picked up was Sal. He asked. It was his birthday."],
 "works_depot": ["ruth", "Coffee machine works. Late bus stops right outside. Gerald brings the biscuits. I'm not crying, it's diesel."],
 "works_solar": ["sal", "The whole town's running on sunshine. I wrote a song about it. I'm told there already is one."],
 "air_museum": ["ava", "They've put the windsock in a glass case. The plaque says \"Walter's Windsock\". I suppose I forgive it."],
 "air_diner": ["lou", "Pancakes with a view! Somebody proposed over the short stack. She said yes. Then she ordered another short stack."],
 "air_raceloop": ["ava", "Everybody who finishes gets a medal. That was Walter's rule. He'd come last eleven times."],
 "m10": ["nan", "A fireplace! I've put Walter's coat on the chair beside it. It looks like he's just popped out."],
 "m11": ["nan", "My old bedroom. I've put a little bed in the other one, too. For when you visit. That's yours, that is."],
 "m12": ["jo", "A pool! Finn's in it already. He's telling it about the squid."],
 "m13": ["harg", "I've done the begonias myself. Gerald's cast have promised to stay on the path. We'll see."],
 "m14": ["nan", "That's everything. There's not one thing left to do. ...Quick, darling, go and loosen a shelf. We'll need somebody to pop round Tuesday."],
}
json.dump({"cast": CAST, "chapters": CHAPTERS, "steps": STEPS, "ending": [list(l) for l in END], "thanks": THANKS},
          open("data/story.json", "w"), indent=1, ensure_ascii=False)
er = {e["id"] for e in json.load(open("data/errands.json"))}
used = {s["errand"] for s in STEPS if "errand" in s}
jobs = {j["type"] for j in json.load(open("data/job_types.json"))}
rs = {r["id"] for r in json.load(open("data/restorations.json"))}
print(len(STEPS), "steps; errands missing:", er - used, "jobs missing:", jobs - {s.get("job") for s in STEPS},
      "restorations unused:", rs - {s.get("site") for s in STEPS} - set(THANKS), "dupe ids:", len(STEPS) - len({s["id"] for s in STEPS}))
print("mansion stages gifted:", sum(s.get("stages", 0) for s in STEPS), "speakers ok:", all(l[0] in CAST for s in STEPS for l in s["before"] + s["after"]))
print("longest line:", max(len(l[1]) for s in STEPS for l in s["before"] + s["after"]))
