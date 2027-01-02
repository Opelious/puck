extends RefCounted
class_name TrainingCatalog

# Structured progressive training tracks for ALL roles:
# - general: Common fundamentals shared across Skaters, Goalies & Referees
# - skater:  Basics -> advanced stickhandling, shooting, passing, faceoffs & checking
# - goalie:  Basics -> crease angles, directional dives, puck covers, stamina & saves
# - referee: Basics -> vantage positioning, faceoffs, stoppages, sightline calls,
#            hold-to-blow manual whistle + penalty wheel, and 5v5 Two-Referee Crew!

const TRACKS := [
	{
		"id": "general",
		"name": "GENERAL BASICS",
		"short": "GENERAL",
		"role": "skater",
		"color": Color(0.20, 0.80, 0.62),
		"desc": "Core skating, braking, turbo/stamina & rink awareness shared across every role.",
	},
	{
		"id": "skater",
		"name": "SKATER TRAINING",
		"short": "SKATER",
		"role": "skater",
		"color": Color(0.16, 0.72, 1.0),
		"desc": "Stickhandling, poke checks, charged slapshots, elevation, one-timers, faceoffs & checks.",
	},
	{
		"id": "goalie",
		"name": "GOALIE TRAINING",
		"short": "GOALIE",
		"role": "goalie",
		"color": Color(0.46, 0.52, 0.96),
		"desc": "Crease angles, directional dives, covering the puck, stamina management & clearing rebounds.",
	},
	{
		"id": "referee",
		"name": "REFEREE TRAINING",
		"short": "REFEREE",
		"role": "referee",
		"color": Color(0.95, 0.72, 0.16),
		"desc": "Vantage positioning, faceoffs, stoppages, sightline calls, manual whistle/wheel & 5v5 Two-Ref Crew!",
	},
]

const LESSONS := {
	"general": [
		{
			"id": "gen_skate_look",
			"track": "general",
			"title": "Skating & Camera Look",
			"difficulty": "BASIC",
			"role": "skater",
			"has_video": true,
			"demo_type": "skate_look",
			"summary": "Carve smoothly across the ice and look around the rink. Every role uses the same responsive physics skating.",
			"controls": "WASD / Left Stick: Skate   •   Mouse / Right Stick: Look   •   V / R3: Toggle 1st/3rd Cam",
			"steps": [
				"Use WASD (or Left Stick) to build gliding speed across the ice.",
				"Sweep the Mouse (or Right Stick) to scan left and right while skating.",
				"Skate through the glowing target ring ahead on the ice.",
			],
			"goal_text": "Skate to speed & reach the glowing ice marker",
			"target_count": 1,
			"setup": {"bots_blue": 0, "bots_coral": 0, "goalies": false, "two_refs": false, "ref_on": false},
		},
		{
			"id": "gen_hockey_stop",
			"track": "general",
			"title": "Hockey Stop & Edge Control",
			"difficulty": "BASIC",
			"role": "skater",
			"has_video": true,
			"demo_type": "hockey_stop",
			"summary": "Ice carries real momentum! Cutting into reverse digs your edges in, throws snow spray, and gives a quick re-acceleration push.",
			"controls": "Build Speed -> Press Opposite Direction (W then S, or A then D)",
			"steps": [
				"Skate briskly forward until you are gliding fast.",
				"Snap your movement input into the opposite direction to dig your skates in.",
				"Perform 2 sharp Hockey Stops (watch for the snow spray burst!).",
			],
			"goal_text": "Perform sharp Hockey Stops",
			"target_count": 2,
			"setup": {"bots_blue": 0, "bots_coral": 0, "goalies": false, "two_refs": false, "ref_on": false},
		},
		{
			"id": "gen_turbo_boost",
			"track": "general",
			"title": "Stamina & Action Costs",
			"difficulty": "INTERMEDIATE",
			"role": "skater",
			"has_video": true,
			"demo_type": "turbo_dial",
			"summary": "Watch the Stamina Dial in the bottom-right: Body Checks, Shots, and Poke Checks all consume Stamina and require enough Stamina to execute. Drop Passes (Q) are always free!",
			"controls": "Shift: Body Check (45%)   •   F: Poke Check (17.5%)   •   LMB: Shot (15%–35%)",
			"steps": [
				"Press Shift (Body Check) or F (Poke Check) to spend Stamina.",
				"Notice how the bottom-right Stamina Dial drains, then turns Yellow as it recharges.",
				"Pause actions briefly and let your Stamina dial recharge back toward full.",
			],
			"goal_text": "Spend Stamina on an action and let your dial recharge",
			"target_count": 1,
			"setup": {"bots_blue": 0, "bots_coral": 0, "goalies": false, "two_refs": false, "ref_on": false},
		},
		{
			"id": "gen_puck_vision",
			"track": "general",
			"title": "Puck & Teammate Indicators",
			"difficulty": "INTERMEDIATE",
			"role": "skater",
			"has_video": true,
			"demo_type": "puck_vision",
			"summary": "Whenever the puck leaves your camera view, a glowing directional edge pointer shows where it is and how many meters away.",
			"controls": "Follow the Cyan Edge Arrow to locate the puck, then touch it on the ice!",
			"steps": [
				"You start facing away from the puck — spot the directional arrow on your screen edge.",
				"Turn around using the indicator and skate over to collect the puck.",
				"Teammates also display overhead chevrons and edge pointers during team play.",
			],
			"goal_text": "Follow the edge indicator & touch the puck behind you",
			"target_count": 1,
			"setup": {"bots_blue": 1, "bots_coral": 0, "goalies": false, "two_refs": false, "ref_on": false},
		},
	],

	"skater": [
		{
			"id": "sk_dribble_dangle",
			"track": "skater",
			"title": "Stickhandling & Free-Stick Dangle",
			"difficulty": "BASIC",
			"role": "skater",
			"has_video": true,
			"demo_type": "dangle",
			"summary": "Keep the puck glued near your tape while skating, and hold RMB (or LT) to enter Free-Stick Dangle mode to pull slick left-right dekes.",
			"controls": "Skate near puck to carry   •   Hold RMB / LT + Move Mouse: Free-Stick Dangle",
			"steps": [
				"Pick up the puck in front of you on your stick blade.",
				"Hold RMB (or LT) and sweep side-to-side to dangle the blade wide.",
				"Carry the puck forward past the target ring while stickhandling.",
			],
			"goal_text": "Use Free-Stick Dangle with the puck & carry into the zone",
			"target_count": 1,
			"setup": {"bots_blue": 0, "bots_coral": 0, "goalies": false, "two_refs": false, "ref_on": false},
		},
		{
			"id": "sk_poke_check",
			"track": "skater",
			"title": "Clean Poke Check (Avoid Tripping)",
			"difficulty": "BASIC",
			"role": "skater",
			"has_video": true,
			"demo_type": "poke_check",
			"summary": "Quick-tap LMB (without the puck) or press F / RB to poke-check loose pucks away. Aim for the puck, not skates — poking feet too often draws a Tripping penalty!",
			"controls": "F / RB  or  Quick-Tap LMB (without puck): Poke Check",
			"steps": [
				"Skate within stick reach of the puck in front of the opponent.",
				"Press F (or quick-tap LMB) to poke the puck cleanly away.",
				"Land 2 clean pokes on the puck.",
			],
			"goal_text": "Land clean Poke Checks on the puck",
			"target_count": 2,
			"setup": {"bots_blue": 0, "bots_coral": 1, "goalies": false, "two_refs": false, "ref_on": false},
		},
		{
			"id": "sk_charged_shot",
			"track": "skater",
			"title": "Charged Wrist & Sweet-Spot Slapshot",
			"difficulty": "INTERMEDIATE",
			"role": "skater",
			"has_video": true,
			"demo_type": "charged_shot",
			"summary": "Hold LMB (or RT) to wind up your stick. Standing or gliding charges FASTER than skating! Release inside the golden sweet-spot band (76%-88%) for a rocket slapshot — or tap RMB to cancel your windup.",
			"controls": "Hold LMB / RT: Charge Shot   •   Release in Gold Band: Sweet-Spot Slapshot   •   RMB: Cancel",
			"steps": [
				"Line up on the puck facing the net and ease off WASD to charge faster.",
				"Hold LMB until the side meter climbs into the bright yellow-gold sweet spot.",
				"Release LMB to fire 2 strong charged shots toward the net!",
			],
			"goal_text": "Fire charged shots (>55% power)",
			"target_count": 2,
			"setup": {"bots_blue": 0, "bots_coral": 0, "goalies": false, "two_refs": false, "ref_on": false},
		},
		{
			"id": "sk_elevate_glass",
			"track": "skater",
			"title": "Aim High, Top-Shelf & Shattering Glass",
			"difficulty": "INTERMEDIATE",
			"role": "skater",
			"has_video": true,
			"demo_type": "elevate_shot",
			"summary": "Hold Space or E (LB) to switch your reticle into Elevated Aim mode. Aim above the crossbar to snipe top-shelf — or blast a full-power slapshot off the glass to shatter it!",
			"controls": "Hold Space / E / LB: Aim High (Reticle Shifts!)   •   Hold & Release LMB: Elevated Shot",
			"steps": [
				"Hold Space (or E) and notice your center reticle switch to Aim-High mode.",
				"Look up toward the top shelf of the net or the glass above the boards.",
				"Fire 2 elevated shots while holding Aim High.",
			],
			"goal_text": "Fire elevated Aim-High shots",
			"target_count": 2,
			"setup": {"bots_blue": 0, "bots_coral": 0, "goalies": false, "two_refs": false, "ref_on": false},
		},
		{
			"id": "sk_drop_pass_onetimer",
			"track": "skater",
			"title": "Drop Pass, One-Timers & Team Pressure",
			"difficulty": "ADVANCED",
			"role": "skater",
			"has_video": true,
			"demo_type": "onetimer",
			"summary": "Chain clean passes and Drop Passes (Q — always free, even at 0 Stamina!) to build behind-the-scenes Team Sustained Pressure (faster Stamina regen, relieved after a goal!). Press R to call for a pass and hold LMB early to rip a Golden One-Timer!",
			"controls": "Q: Drop Pass   •   R / Y: Call for Pass   •   Hold LMB Early: Slapshot One-Timer",
			"steps": [
				"Press R (or Y) to call a cross-ice feed from your teammate.",
				"Hold LMB while the pass is sliding toward you to wind up your stick.",
				"Release as the puck arrives to fire a crisp pass/one-timer play (or press Q with puck for a Drop Pass)!",
			],
			"goal_text": "Complete a Drop Pass or One-Timer play",
			"target_count": 1,
			"setup": {"bots_blue": 1, "bots_coral": 0, "goalies": false, "two_refs": false, "ref_on": false, "feeder": true},
		},
		{
			"id": "sk_faceoff_rps",
			"track": "skater",
			"title": "Watch-the-Ref Faceoff Duel (RPS)",
			"difficulty": "ADVANCED",
			"role": "skater",
			"has_video": true,
			"demo_type": "faceoff_rps",
			"summary": "No 3-2-1 countdown — watch the Referee's hand! Pick your Rock-Paper-Scissors counter as the puck drops: Draw Back (S/R) beats Tie-Up, Quick Win (W/LMB) beats Draw Back, Tie-Up (Shift/F) beats Quick Win.",
			"controls": "S / R: Draw Back (Pass to Mate)   •   W / LMB: Quick Win   •   Shift / F: Tie-Up",
			"steps": [
				"Watch the Referee's arm holding the puck over the dot.",
				"Time your RPS move (Draw Back, Quick Win, or Tie-Up) on the drop.",
				"Complete the faceoff drop cleanly to advance!",
			],
			"goal_text": "Execute a timed Faceoff move on the ref's drop",
			"target_count": 1,
			"setup": {"bots_blue": 1, "bots_coral": 2, "goalies": true, "two_refs": false, "ref_on": true, "faceoff_start": true},
		},
		{
			"id": "sk_body_check",
			"track": "skater",
			"title": "Body Checks & Glass Hits",
			"difficulty": "ADVANCED",
			"role": "skater",
			"has_video": true,
			"demo_type": "body_check",
			"summary": "Press Shift (or A / L3) with at least 45% Stamina to lunge into a Body Check. Heavy hits near the boards can shatter glass and send opponents flying over the boards — just watch for Boarding penalties!",
			"controls": "Skate Toward Opponent -> Press Shift / A / L3: Body Check Lunge",
			"steps": [
				"Line up a skater skating near the center ice lane.",
				"Build momentum and press Shift to lunge into a Body Check.",
				"Land 1 solid body check on an opposing skater.",
			],
			"goal_text": "Land a solid Body Check on an opponent",
			"target_count": 1,
			"setup": {"bots_blue": 0, "bots_coral": 1, "goalies": false, "two_refs": false, "ref_on": false},
		},
	],

	"goalie": [
		{
			"id": "gl_crease_angle",
			"track": "goalie",
			"title": "Crease Angles & Lateral Tracking",
			"difficulty": "BASIC",
			"role": "goalie",
			"has_video": true,
			"demo_type": "goalie_angle",
			"summary": "As Goalie, stay square to the puck at the top of the blue crease. Smooth lateral pushes cut down the shooter's open net angle without draining your stamina bar.",
			"controls": "WASD / Left Stick: Crease Shuffle   •   Mouse / Right Stick: Track Puck",
			"steps": [
				"Move laterally across the blue crease to stay square to the puck.",
				"Watch your stamina dial in the bottom-right — steady positioning preserves stamina!",
				"Track across both posts and square up on the target marker.",
			],
			"goal_text": "Square up on both crease posts",
			"target_count": 2,
			"setup": {"bots_blue": 0, "bots_coral": 0, "goalies": false, "two_refs": false, "ref_on": false},
		},
		{
			"id": "gl_directional_dive",
			"track": "goalie",
			"title": "Directional Crease Dive",
			"difficulty": "BASIC",
			"role": "goalie",
			"has_video": true,
			"demo_type": "goalie_dive",
			"summary": "When a cross-crease pass or snipe beats your shuffle, hold a direction (A/D) and press Shift (A / L3) to launch a full-extension Directional Dive across the crease!",
			"controls": "Hold Direction (A / D / W / S) + Press Shift / A / L3: Directional Dive",
			"steps": [
				"Hold Left (A) or Right (D) toward the far post.",
				"Press Shift (or A / L3) to launch a directional crease dive.",
				"Perform 2 directional dives (left and right) while watching your stamina cost.",
			],
			"goal_text": "Execute Directional Crease Dives",
			"target_count": 2,
			"setup": {"bots_blue": 0, "bots_coral": 0, "goalies": false, "two_refs": false, "ref_on": false},
		},
		{
			"id": "gl_cover_puck",
			"track": "goalie",
			"title": "Cover / Freeze the Puck",
			"difficulty": "INTERMEDIATE",
			"role": "goalie",
			"has_video": true,
			"demo_type": "goalie_cover",
			"summary": "When a rebound sits loose in your crease under pressure, press F or Q (X) to smother the puck under your glove and force a Referee stoppage whistle!",
			"controls": "Move Close to Puck -> Press F or Q / X: Cover & Freeze Puck",
			"steps": [
				"Skate up to the loose puck resting inside your blue crease.",
				"Press F or Q to smother and freeze the puck cleanly.",
				"Notice how freezing play gives your team a breather and triggers a faceoff!",
			],
			"goal_text": "Cover & freeze the loose puck in your crease",
			"target_count": 1,
			"setup": {"bots_blue": 0, "bots_coral": 0, "goalies": false, "two_refs": false, "ref_on": true},
		},
		{
			"id": "gl_stamina_sweat",
			"track": "goalie",
			"title": "Stamina Exhaustion & Laboured Recovery",
			"difficulty": "INTERMEDIATE",
			"role": "goalie",
			"has_video": true,
			"demo_type": "goalie_stamina",
			"summary": "For Goalies, the bottom-right dial is your STAMINA bar (not turbo!). Draining below 25% makes you sweat profusely and makes crease moves feel slow to initiate & laboured until you recover!",
			"controls": "Spend Stamina (Dives) -> Hold Still to Recover Stamina Above 25%",
			"steps": [
				"Perform rapid dives to experience dropping below 25% stamina (sweating & laboured starts!).",
				"Then pause in your crease and let your stamina recharge smoothly back above 45%.",
				"During games, cover the puck when exhausted so the opponent can't score on laboured rebounds!",
			],
			"goal_text": "Drain stamina below 30% then recover back above 50%",
			"target_count": 1,
			"setup": {"bots_blue": 0, "bots_coral": 0, "goalies": false, "two_refs": false, "ref_on": false},
		},
		{
			"id": "gl_clear_breakaway",
			"track": "goalie",
			"title": "Live Saves & Rebound Clearing",
			"difficulty": "ADVANCED",
			"role": "goalie",
			"has_video": true,
			"demo_type": "goalie_save",
			"summary": "Face live shots from the Shooter Bot! Square up, stop the puck with your pads or dive, and press LMB (RT) on rebounds to whip the puck out to the corner.",
			"controls": "WASD + Shift: Stop Shots   •   LMB / RT: Clear / Pass Rebound",
			"steps": [
				"Track the Shooter Bot skating down the slot.",
				"Block incoming shots (or clear a rebound with LMB).",
				"Record 2 clean saves or rebound clears to graduate Goalie Training!",
			],
			"goal_text": "Make clean Saves or Rebound Clears vs Shooter Bot",
			"target_count": 2,
			"setup": {"bots_blue": 0, "bots_coral": 1, "goalies": false, "two_refs": false, "ref_on": false, "shooter": true},
		},
	],

	"referee": [
		{
			"id": "ref_vantage_positioning",
			"track": "referee",
			"title": "Ref Skating & Vantage Positioning",
			"difficulty": "BASIC",
			"role": "referee",
			"has_video": true,
			"demo_type": "ref_vantage",
			"summary": "Refs have a longer, smoother catch-up boost tank (Shift). Stay OUT of traffic (9m-27m from the puck & clear of skaters) to earn the fastest Authority regen and avoid getting hit by the puck!",
			"controls": "WASD: Skate   •   Shift: Smooth Catch-Up Boost   •   Keep 9m-27m Clear Sightline",
			"steps": [
				"Skate out to the glowing side-boards vantage zone (9m-27m from play).",
				"Keep your camera smoothly pointed toward the puck.",
				"Hold clean vantage positioning for 2.5 seconds to watch your Authority climb!",
			],
			"goal_text": "Hold clean Vantage Positioning watching play (2.5s)",
			"target_count": 1,
			"setup": {"bots_blue": 2, "bots_coral": 2, "goalies": true, "two_refs": false, "ref_on": true},
		},
		{
			"id": "ref_faceoff_drop",
			"track": "referee",
			"title": "Faceoff Hold, Fakeouts & Puck Drop",
			"difficulty": "BASIC",
			"role": "referee",
			"has_video": true,
			"demo_type": "ref_faceoff",
			"summary": "You hold the puck in your hand at the dot — players watch YOU instead of a 3-2-1 timer! Move your aim or press RMB to pump a fakeout and make centers flinch, then drop with LMB / Space before timeout.",
			"controls": "Aim / RMB: Fakeout Pump   •   LMB / Space: Drop Puck (+12% Authority)",
			"steps": [
				"Press RMB at the faceoff dot to pump a fakeout at the centers.",
				"Press LMB or Space to drop the puck cleanly within the countdown window.",
				"Complete 1 fakeout + clean puck drop!",
			],
			"goal_text": "Pump a Fakeout (RMB) & Drop the Puck (LMB / Space)",
			"target_count": 1,
			"setup": {"bots_blue": 2, "bots_coral": 2, "goalies": true, "two_refs": false, "ref_on": true, "faceoff_start": true},
		},
		{
			"id": "ref_stoppage_setup",
			"track": "referee",
			"title": "Stoppages, Puck Retrieval & Faceoff Dot",
			"difficulty": "INTERMEDIATE",
			"role": "referee",
			"has_video": true,
			"demo_type": "ref_stoppage",
			"summary": "When play needs a stoppage (covered or out-of-play puck), tap LMB or F immediately for a free Sharp Whistle (+25% Auth). Then skate to pick up the puck and carry it to the CORRECT faceoff dot (+18% Auth)!",
			"controls": "Pending Stoppage: Tap LMB / F   •   Skate to Puck -> Skate Into Correct Circle",
			"steps": [
				"A pending stoppage is active — tap F (or LMB) immediately to blow the whistle.",
				"Skate over to the glowing puck ring to retrieve the puck.",
				"Skate into the highlighted correct faceoff circle to automatically align and set the draw!",
			],
			"goal_text": "Blow pending stoppage, retrieve puck & set the faceoff dot",
			"target_count": 1,
			"setup": {"bots_blue": 2, "bots_coral": 2, "goalies": true, "two_refs": false, "ref_on": true},
		},
		{
			"id": "ref_sightline_calls",
			"track": "referee",
			"title": "Sightline Calls & Live Warnings",
			"difficulty": "INTERMEDIATE",
			"role": "referee",
			"has_video": true,
			"demo_type": "ref_sightline",
			"summary": "You can ONLY confirm-call plays you clearly see with a steady view (shaking your camera blurs sightlines!). Press LMB on a Gold Reticle to call a penalty, or Q / R to issue a Live Warning without stopping play — balance both!",
			"controls": "Hold Steady View -> LMB: Confirm Penalty   •   Q / R: Live Warning (Play Stays Live!)",
			"steps": [
				"Keep your camera steady on the play in front of you.",
				"When the Gold Reticle locks onto the staged infraction, press Q/R (Live Warning) OR LMB (Confirm Penalty).",
				"Avoid spamming only warnings or only penalties — balanced officials earn 115% effectiveness!",
			],
			"goal_text": "Call or Live-Warn the seen infraction with a steady view",
			"target_count": 1,
			"setup": {"bots_blue": 2, "bots_coral": 2, "goalies": true, "two_refs": false, "ref_on": true},
		},
		{
			"id": "ref_manual_whistle_wheel",
			"track": "referee",
			"title": "Hold Manual Whistle & Penalty Wheel",
			"difficulty": "ADVANCED",
			"role": "referee",
			"has_video": true,
			"demo_type": "ref_manual_wheel",
			"summary": "At 100% Authority, HOLD F for 1.0s to raise the whistle to your mouth as the reticle wheel closes (preventing misclicks!). Play pauses so you can calmly locate the EXACT offender, open the Penalty Wheel (LMB / Hold RMB), and spend 55%-95% Authority (valid calls earn fast regen!).",
			"controls": "Hold F (1.0s): Raise & Blow Whistle   •   Aim at Offender -> LMB / Hold RMB -> Pick Penalty",
			"steps": [
				"You start at 100% Authority — HOLD F for a full 1.0 second until the whistle blows.",
				"During the dead-play selection window, aim at the highlighted skater on the ice.",
				"Open the Penalty Wheel (LMB or Hold RMB) and confirm a call (or cancel if you aimed at the wrong player!).",
			],
			"goal_text": "Hold F (1.0s) for Manual Whistle & confirm a Penalty Wheel call",
			"target_count": 1,
			"setup": {"bots_blue": 2, "bots_coral": 2, "goalies": true, "two_refs": false, "ref_on": true},
		},
		{
			"id": "ref_two_ref_system",
			"track": "referee",
			"title": "5v5 Two-Referee Crew (Unique Setup!)",
			"difficulty": "ADVANCED",
			"role": "referee",
			"has_video": true,
			"demo_type": "ref_two_ref",
			"summary": "5v5 matches deploy TWO Referees working as one unit! Lead Ref (REF 1) tracks the +X deep/puck end while Back Ref (REF 2) patrols the opposite -X trail wing. Authority regen is HALVED (0.5x), neither ref can interfere while the partner is making a call, and bad calls hurt shared UNIT credibility (slowing regen & adding decay for BOTH refs!).",
			"controls": "Split Ice (+X vs -X)   •   Respect Partner Call Lock   •   Make Good Calls to Lift Shared Unit",
			"steps": [
				"Notice REF 2 patrolling the opposite wing in this live 5v5 scrimmage!",
				"First, hold your Lead Ref (+X) zone clear of REF 2 while observing your partner's active call (stand by — zero interference!).",
				"Once the call lock clears, make 1 clean call (LMB Penalty or Q/R Live Warning) to boost your halved Authority & shared Unit Credibility!",
			],
			"goal_text": "Respect Partner Call Lock, then make 1 clean call in 5v5 Two-Ref mode",
			"target_count": 1,
			"setup": {"bots_blue": 5, "bots_coral": 5, "goalies": true, "two_refs": true, "ref_on": true},
		},
	],
}


static func get_tracks() -> Array:
	return TRACKS


static func get_track_info(track_id: String) -> Dictionary:
	for t in TRACKS:
		if str(t["id"]) == track_id:
			return t
	return TRACKS[0]


static func get_lessons(track_id: String) -> Array:
	return LESSONS.get(track_id, LESSONS["general"])


static func get_lesson(track_id: String, lesson_idx: int) -> Dictionary:
	var arr: Array = get_lessons(track_id)
	if arr.is_empty():
		return {}
	var idx := clampi(lesson_idx, 0, arr.size() - 1)
	return arr[idx]


static func find_lesson_by_id(lesson_id: String) -> Dictionary:
	for tid in LESSONS.keys():
		var arr: Array = LESSONS[tid]
		for i in range(arr.size()):
			if str(arr[i]["id"]) == lesson_id:
				return {"track_id": tid, "index": i, "lesson": arr[i]}
	return {}
