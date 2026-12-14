class_name DailyScreen
extends CenterContainer

const UI := preload("res://src/ui_theme.gd")

func populate(challenge: DailyChallenge, profile: PlayerProfile, active: CampaignAttempt,
		can_register: bool, begin: Callable, resume: Callable, back: Callable, confirming: bool) -> void:
	var menu := UI.menu_panel(self, "Daily Challenge", 440)
	menu.add_child(UI.label("%s UTC  ·  Ruleset %d" % [challenge.date, DailyChallenge.RULESET], 14, UI.MUTED))
	menu.add_child(HSeparator.new())
	var headline := UI.label(challenge.seed, 36, UI.ACCENT)
	headline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu.add_child(headline)
	var summary := UI.label("%d pts   ·   %d waves" % [challenge.score, challenge.length], 14, UI.WORD)
	summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu.add_child(summary)
	menu.add_child(HSeparator.new())
	if confirming:
		menu.add_child(UI.label("Saving official attempt…", 15, UI.MUTED))
		return
	menu.add_child(UI.label("Fixed opening   ·   " + CampaignConfig.STANDARD + "   ·   No mastery", 14, UI.MUTED))
	var id := profile.official_id(challenge.date)
	var active_today: bool = active != null and active.daily.get("date") == challenge.date
	var result: Dictionary = profile.campaigns.get(id, {})
	var status := "Official attempt available"
	if active_today and active.is_official():
		status = "Official attempt unfinished" if not id.is_empty() else "Official start pending storage"
	elif not result.is_empty():
		status = "Official result  ·  %s" % ResultShare.outcome(result)
	elif not id.is_empty():
		status = "Official attempt abandoned"
	elif not can_register:
		status = "Official storage unavailable. Practice is available."
	menu.add_child(UI.label(status, 15, UI.MUTED))
	print("WORDCRAFT_DAILY ", status)
	var focus: Button
	if active != null and not active.daily.is_empty():
		var caption := "Continue %s · %s" % [active.daily.date, ResultShare.designation(active.daily)]
		focus = UI.button(menu, caption, resume)
	if id.is_empty() and not (active_today and active.is_official()) and can_register:
		var official := UI.button(menu, "Start official attempt…", begin.bind(challenge, true))
		if focus == null:
			focus = official
	if not id.is_empty() or active_today or not can_register:
		var practice := UI.button(menu, "Start practice", begin.bind(challenge, false))
		if focus == null:
			focus = practice
	menu.add_child(HSeparator.new())
	menu.add_child(UI.label("Recent daily results", 17))
	var count := 0
	for record: Dictionary in profile.recent():
		var daily: Dictionary = record.get("daily", {})
		if daily.is_empty():
			continue
		menu.add_child(UI.label("%s  ·  %s  ·  %s %s  ·  %d/%d" % [
			DailyChallenge.identifier(daily.date, int(daily.ruleset)), record.seed,
			ResultShare.designation(daily), ResultShare.outcome(record).to_lower(), record.cleared, record.length], 14))
		count += 1
		if count == 4:
			break
	if count == 0:
		menu.add_child(UI.label("No daily results yet.", 14, UI.MUTED))
	UI.button(menu, "Back", back)
	focus.grab_focus()
