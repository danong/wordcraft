extends SceneTree

func _initialize() -> void:
	var corpus := PlayableCorpus.new()
	assert(corpus.corpus_ready and corpus.common_words().size() == 1000)
	var run := GameSession.new(null, corpus, false)
	for seed_value in 64:
		run.rng.seed = seed_value
		run.rack = ""
		run.refill()
		assert(run.rack.length() == run.rack_capacity)
		assert(GameSession.covers_five(run.rack, corpus.common_words()))
	quit()
