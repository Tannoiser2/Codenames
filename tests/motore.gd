extends SceneTree
## Partite automatiche: controlla che le regole tengano in tutti i casi.
## Uso: godot --headless --path . -s tests/motore.gd

func _init() -> void:
	var errori := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var esiti := {}
	for modo in ["classico", "immagini", "duet"]:
		for g in 1500:
			var fant := "" if g % 3 else ("R" if g % 2 else "B")
			var st := Motore.nuova({"modo": modo, "seme": g, "fantasma": fant if modo != "duet" else ""})
			# controlli sulla distribuzione
			if modo == "duet":
				var va := 0; var vb := 0; var aa := 0; var ab := 0; var tot := 0
				for c in st.carte:
					va += int(c.a == "V"); vb += int(c.b == "V"); aa += int(c.a == "A"); ab += int(c.b == "A")
					tot += int(c.a == "V" or c.b == "V")
				if va != 9 or vb != 9 or aa != 3 or ab != 3 or tot != 15:
					errori += 1; print("chiave duet sbagliata")
			else:
				var n := 25 if modo == "classico" else 20
				if st.carte.size() != n:
					errori += 1; print("carte: ", st.carte.size())
				var parole := {}
				for c in st.carte:
					parole[str(c.p)] = 1
				if parole.size() != n:
					errori += 1; print("carte doppie")
			var giri := 0
			while st.vincitore == "" and giri < 200:
				giri += 1
				if st.fase == "indizio":
					var num := rng.randi_range(-1, 4)
					var e := Motore.dai_indizio(st, "PAROLA%d" % giri, num)
					if e != "":
						errori += 1; print("indizio rifiutato: ", e); break
					continue
				var scelte: Array = []
				for i in st.carte.size():
					if Motore.toccabile(st, i):
						scelte.append(i)
				if scelte.is_empty():
					errori += 1; print("nessuna carta toccabile ", modo, " ", st.fase); break
				if st.modo == "duet" and st.morte:
					st.datore = "A" if rng.randi() % 2 else "Z"
				# a volte ci si ferma
				if st.tentativi > 0 and rng.randf() < 0.15 and not (st.modo == "duet" and st.morte):
					Motore.passa(st, rng)
					continue
				# di solito si tocca una carta giusta (come farebbe una squadra brava)
				var i: int = scelte[rng.randi_range(0, scelte.size() - 1)]
				if rng.randf() < 0.6:
					for k in scelte:
						var id := Motore.chiave(st, k, st.datore if st.modo == "duet" else "")
						if (st.modo == "duet" and id == "V") or (st.modo != "duet" and id == st.turno):
							i = k; break
				if Motore.tocca(st, i, rng) == "":
					errori += 1; print("tocco rifiutato"); break
			if st.vincitore == "":
				errori += 1; print("partita senza fine ", modo)
			var k: String = modo + ":" + st.motivo
			esiti[k] = esiti.get(k, 0) + 1
			# coerenza finale
			if modo != "duet" and st.motivo == "agenti":
				var sq: String = st.vincitore
				var coperte := 0
				for c in st.carte:
					if c.id == sq and c.s == "":
						coperte += 1
				if coperte != 0:
					errori += 1; print("vittoria con agenti ancora coperti")
	# indizi non validi
	var st2 := Motore.nuova({"modo": "classico", "seme": 3})
	var w: String = st2.carte[0].p
	if Motore.indizio_valido(st2, w, 2) == "":
		errori += 1; print("parola del tavolo accettata come indizio")
	if Motore.indizio_valido(st2, "", 2) == "":
		errori += 1; print("indizio vuoto accettato")
	print("esiti: ", esiti)
	print("ERRORI: ", errori)
	quit(1 if errori else 0)
