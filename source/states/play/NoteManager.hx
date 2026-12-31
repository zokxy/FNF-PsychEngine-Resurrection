package states.play;

import backend.Song.SwagSection;
import backend.Song.SwagSong;
import backend.Song.StrumLineData;
import flixel.FlxBasic;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.util.FlxSort;
import objects.Character;
import objects.Note;
import objects.NoteSplash;
import objects.StrumNote;
import states.PlayState;

class NoteManager extends FlxTypedGroup<FlxBasic>
{
	public var strumLines:Array<StrumLine> = [];
	public var opponentLine:StrumLine;
	public var playerLine:StrumLine;

	public var strumLineNotes:FlxTypedGroup<StrumNote> = new FlxTypedGroup<StrumNote>();
	public var notes:FlxTypedGroup<Note> = new FlxTypedGroup<Note>();
	public var unspawnNotes:Array<Note> = [];
	public var grpNoteSplashes:FlxTypedGroup<NoteSplash> = new FlxTypedGroup<NoteSplash>();

	public var spawnTime:Float = 2000;
	public var skipArrowStartTween:Bool = false;
	public var totalColumns:Int = 4;

	var _spawnedBatch:Array<Note> = [];

	var _susNoShader:Array<Note> = [];
	var _susBuckets:Array<Array<Note>> = [[], [], [], []];
	var _susOther:Array<Note> = [];
	var _headNoShader:Array<Note> = [];
	var _headBuckets:Array<Array<Note>> = [[], [], [], []];
	var _headOther:Array<Note> = [];

	public function new()
	{
		super();

		opponentLine = addStrumLine(false);
		playerLine = addStrumLine(true);

		add(strumLineNotes);
		add(notes);
		add(grpNoteSplashes);
	}

	public function addStrumLine(isPlayer:Bool = false, ?characters:Array<Character>, ?x:Null<Float>, ?y:Null<Float>, keysCount:Int = 4, scaleMult:Float = 1):StrumLine
	{
		var line = new StrumLine(strumLines.length, isPlayer, keysCount);
		line.characters = characters;
		line.customX = x;
		line.customY = y;
		line.scaleMult = scaleMult;
		strumLines.push(line);
		return line;
	}

	public function loadStrumLines(dataList:Array<StrumLineData>, resolveChar:(String, Int)->Character):Void
	{
		if (dataList == null || dataList.length == 0) return;

		for (i in 0...dataList.length)
		{
			var data = dataList[i];
			var line = (i < strumLines.length) ? strumLines[i] : addStrumLine(data.type == 1);
			line.applyData(data);

			if (data.characters != null && data.characters.length > 0)
			{
				var chars:Array<Character> = [];
				for (name in data.characters)
				{
					var c = resolveChar(name, data.type);
					if (c != null && !chars.contains(c)) chars.push(c);
				}
				if (chars.length > 0) line.characters = chars;
			}
		}
	}

	public inline function getStrumLine(note:Note):StrumLine
	{
		var id = note.strumLineID;
		if (id < 0 || id >= strumLines.length)
			id = note.mustPress ? 1 : 0;
		return strumLines[id];
	}

	public inline function isNoteControllable(note:Note):Bool
	{
		var line = getStrumLine(note);
		return line != null && line.isPlayer && !line.cpuControlled;
	}

	public function getMaxPlayerKeys():Int
	{
		var maxKeys = totalColumns;
		for (line in strumLines)
			if (line.isPlayer && line.keysCount > maxKeys)
				maxKeys = line.keysCount;
		return maxKeys;
	}

	public function generateStaticArrows(player:Int, isStoryMode:Bool):Void
	{
		var line = strumLines[player];
		if (line != null)
			line.generate(strumLineNotes, isStoryMode, skipArrowStartTween);
	}

	public function generateAllArrows(isStoryMode:Bool):Void
	{
		for (line in strumLines)
			line.generate(strumLineNotes, isStoryMode, skipArrowStartTween);
	}

	public function layoutLines(?scale:Null<Float>, margin:Float = 32):Void
	{
		var active = [for (l in strumLines) if (l.visible) l];
		if (active.length <= 0) return;

		var autoScale = scale != null ? scale : (active.length > 2 ? Math.min(1.0, (FlxG.width - margin * (active.length + 1)) / (active.length * totalColumns * Note.swagWidth)) : 1.0);
		var totalLinesWidth = 0.0;
		for (l in active) totalLinesWidth += l.keysCount * l.spacing * autoScale;

		var gap = (FlxG.width - totalLinesWidth) / (active.length + 1);
		var curX = gap;
		for (l in active)
		{
			var y = l.customY != null ? l.customY : (l.isDownScroll() ? FlxG.height - 150 : 50);
			l.setPosition(curX, y, null, autoScale);
			curX += (l.keysCount * l.spacing * autoScale) + gap;
		}
	}

	public function assignNotesToLine(lineID:Int, filter:Note->Bool):Void
	{
		if (lineID < 0 || lineID >= strumLines.length) return;
		var line = strumLines[lineID];
		for (n in unspawnNotes)
		{
			if (n != null && filter(n))
			{
				n.strumLineID = lineID;
				n.mustPress = line.isPlayer;
			}
		}
		for (n in notes.members)
		{
			if (n != null && filter(n))
			{
				n.strumLineID = lineID;
				n.mustPress = line.isPlayer;
			}
		}
	}

	inline function drawNoteList(list:Array<Note>):Void
	{
		var len:Int = list.length;
		for (i in 0...len)
			list[i].draw();
		if (len > 0) list.resize(0);
	}

	override public function draw():Void
	{
		@:privateAccess
		var oldDefaultCameras = FlxCamera._defaultCameras;
		@:privateAccess
		if (_cameras != null)
			FlxCamera._defaultCameras = _cameras;

		var drawNotes:Bool = (notes.visible && notes.exists && notes.members.length > 0);
		if (drawNotes)
		{
			var rgbShaders = Note.globalRgbShaders;
			var s0 = (rgbShaders.length > 0 && rgbShaders[0] != null) ? rgbShaders[0].shader : null;
			var s1 = (rgbShaders.length > 1 && rgbShaders[1] != null) ? rgbShaders[1].shader : null;
			var s2 = (rgbShaders.length > 2 && rgbShaders[2] != null) ? rgbShaders[2].shader : null;
			var s3 = (rgbShaders.length > 3 && rgbShaders[3] != null) ? rgbShaders[3].shader : null;

			var mems = notes.members;
			var mLen:Int = mems.length;
			for (i in 0...mLen)
			{
				var n = mems[i];
				if (n == null || !n.exists || !n.visible) continue;
				var line = getStrumLine(n);
				if (line != null && !line.visible) continue;

				var sh = n.shader;
				if (n.isSustainNote)
				{
					if (sh == null) _susNoShader.push(n);
					else if (sh == s0) _susBuckets[0].push(n);
					else if (sh == s1) _susBuckets[1].push(n);
					else if (sh == s2) _susBuckets[2].push(n);
					else if (sh == s3) _susBuckets[3].push(n);
					else _susOther.push(n);
				}
				else
				{
					if (sh == null) _headNoShader.push(n);
					else if (sh == s0) _headBuckets[0].push(n);
					else if (sh == s1) _headBuckets[1].push(n);
					else if (sh == s2) _headBuckets[2].push(n);
					else if (sh == s3) _headBuckets[3].push(n);
					else _headOther.push(n);
				}
			}

			@:privateAccess var prevNotesCams = FlxCamera._defaultCameras;
			@:privateAccess if (notes._cameras != null) FlxCamera._defaultCameras = notes._cameras;
			drawNoteList(_susNoShader);
			drawNoteList(_susBuckets[0]);
			drawNoteList(_susBuckets[1]);
			drawNoteList(_susBuckets[2]);
			drawNoteList(_susBuckets[3]);
			drawNoteList(_susOther);
			@:privateAccess FlxCamera._defaultCameras = prevNotesCams;
		}

		if (strumLineNotes.visible && strumLineNotes.exists)
			strumLineNotes.draw();

		if (drawNotes)
		{
			@:privateAccess var prevNotesCams = FlxCamera._defaultCameras;
			@:privateAccess if (notes._cameras != null) FlxCamera._defaultCameras = notes._cameras;
			drawNoteList(_headNoShader);
			drawNoteList(_headBuckets[0]);
			drawNoteList(_headBuckets[1]);
			drawNoteList(_headBuckets[2]);
			drawNoteList(_headBuckets[3]);
			drawNoteList(_headOther);
			@:privateAccess FlxCamera._defaultCameras = prevNotesCams;
		}

		if (grpNoteSplashes.visible && grpNoteSplashes.exists)
			grpNoteSplashes.draw();

		for (m in members)
		{
			if (m != null && m != strumLineNotes && m != notes && m != grpNoteSplashes && m.exists && m.visible)
				m.draw();
		}

		@:privateAccess FlxCamera._defaultCameras = oldDefaultCameras;
	}

	static inline function getStepCrochetAt(bpmMap:Array<backend.Conductor.BPMChangeEvent>, len:Int, time:Float, fallback:Float):Float
	{
		if (len <= 0) return fallback;
		var lo:Int = 0;
		var hi:Int = len - 1;
		var found:Int = -1;
		while (lo <= hi)
		{
			var mid:Int = (lo + hi) >> 1;
			if (bpmMap[mid].songTime <= time)
			{
				found = mid;
				lo = mid + 1;
			}
			else
				hi = mid - 1;
		}
		if (found >= 0 && bpmMap[found].stepCrochet > 0)
			return bpmMap[found].stepCrochet;
		return fallback;
	}

	public function loadChart(songData:SwagSong, playbackRate:Float):Array<String>
	{
		Note.minMultSpeed=1.0;
		var noteTypes:Array<String> = [];
		var oldNote:Note = null;
		var ghostNotesCaught = 0;
		var daBpm = Conductor.bpm;
		var bpmMap = Conductor.bpmChangeMap;
		var bpmMapLen:Int = (bpmMap != null) ? bpmMap.length : 0;

		var ghostLookup = [];
		var removedNotes = new Map<Note, Bool>();

		for (section in songData.notes)
		{
			if (section.changeBPM == true && section.bpm != null && daBpm != section.bpm)
				daBpm = section.bpm;

			var curStepCrochet:Float = (60.0 / daBpm) * 1000.0 / 4.0;
			var secNotes = section.sectionNotes;
			var secLen:Int = secNotes.length;

			for (i in 0...secLen)
			{
				final songNotes:Array<Dynamic> = secNotes[i];
				var noteTime:Float = songNotes[0];
				var rawData = Std.int(songNotes[1]);
				if (rawData < 0) continue;

				var noteColumn = rawData % totalColumns;
				var holdLength:Float = songNotes[2];
				if (Math.isNaN(holdLength)) holdLength = 0.0;

				var rawType:Dynamic = songNotes[3];
				var noteType = '';
				if (Std.isOfType(rawType, String))
					noteType = rawType;
				else if (rawType != null)
				{
					var typeIdx = Std.int(rawType);
					if (typeIdx >= 0 && typeIdx < Note.defaultNoteTypes.length)
						noteType = Note.defaultNoteTypes[typeIdx];
				}

				var lineID = (rawData < totalColumns) ? 1 : (rawData < totalColumns * 2 ? 0 : Std.int(rawData / totalColumns));
				while (strumLines.length <= lineID)
					addStrumLine(false);

				var line = strumLines[lineID];
				var gottaHitNote = line.isPlayer;

				var laneIdx:Int = lineID * totalColumns + noteColumn;
				while (ghostLookup.length <= laneIdx)
					ghostLookup.push(null);
				var laneMap = ghostLookup[laneIdx];
				if (laneMap == null)
				{
					laneMap = new Map<Int, Array<Note>>();
					ghostLookup[laneIdx] = laneMap;
				}

				var adjTime:Float = noteTime + ClientPrefs.data.noteOffset;
				var timeBucket:Int = Math.floor(adjTime);
				for (off in -1...2)
				{
					var bList = laneMap.get(timeBucket + off);
					if (bList == null) continue;
					var bi = bList.length - 1;
					while (bi >= 0)
					{
						var evilNote = bList[bi];
						if (evilNote.noteType == noteType && Math.abs(adjTime - evilNote.strumTime) < 1.0)
						{
							if (evilNote.tail != null)
							{
								for (tail in evilNote.tail)
								{
									removedNotes.set(tail, true);
									tail.destroy();
								}
							}
							if (oldNote == evilNote) oldNote = null;
							removedNotes.set(evilNote, true);
							evilNote.destroy();
							bList.splice(bi, 1);
							ghostNotesCaught++;
						}
						bi--;
					}
				}
				var bucket = laneMap.get(timeBucket);

				var swagNote = new Note(noteTime, noteColumn, oldNote);
				swagNote.gfNote = (section.gfSection && gottaHitNote == section.mustHitSection);
				swagNote.animSuffix = (section.altAnim && !gottaHitNote) ? "-alt" : "";
				swagNote.mustPress = gottaHitNote;
				swagNote.strumLineID = lineID;
				swagNote.sustainLength = holdLength;
				swagNote.noteType = noteType;
				swagNote.scrollFactor.set();
				unspawnNotes.push(swagNote);

				if (bucket == null)
				{
					bucket = [];
					laneMap.set(timeBucket, bucket);
				}
				bucket.push(swagNote);

				if (swagNote.sustainLength >= curStepCrochet * 0.5)
				{
					var endTime:Float = noteTime + swagNote.sustainLength;
					var curTime:Float = noteTime;
					var prev:Note = swagNote;

					while (curTime < endTime)
					{
						var stepMs:Float = getStepCrochetAt(bpmMap, bpmMapLen, curTime, curStepCrochet);
						var rem:Float = endTime - curTime;

						if (rem <= stepMs * 1.05)
							break;

						var pieceStep:Float = (rem < stepMs * 2.0) ? (rem - stepMs) : stepMs;
						if (pieceStep < 1.0)
							break;

						var sustainNote = new Note(curTime, noteColumn, prev, true);
						sustainNote.isSustainEnd = false;
						sustainNote.stepCrochet = stepMs;
						sustainNote.sustainStep = pieceStep;
						sustainNote.animSuffix = swagNote.animSuffix;
						sustainNote.mustPress = swagNote.mustPress;
						sustainNote.strumLineID = lineID;
						sustainNote.gfNote = swagNote.gfNote;
						sustainNote.noteType = swagNote.noteType;
						sustainNote.scrollFactor.set();
						sustainNote.parent = swagNote;
						unspawnNotes.push(sustainNote);
						swagNote.tail.push(sustainNote);
						applyNoteOffset(sustainNote, lineID, noteColumn);

						prev = sustainNote;
						curTime += pieceStep;
					}

					var endStep:Float = getStepCrochetAt(bpmMap, bpmMapLen, curTime, curStepCrochet);

					var endNote = new Note(curTime, noteColumn, prev, true);
					endNote.isSustainEnd = true;
					endNote.stepCrochet = endStep;
					endNote.sustainStep = endStep;
					endNote.animSuffix = swagNote.animSuffix;
					endNote.mustPress = swagNote.mustPress;
					endNote.strumLineID = lineID;
					endNote.gfNote = swagNote.gfNote;
					endNote.noteType = swagNote.noteType;
					endNote.scrollFactor.set();
					endNote.parent = swagNote;
					unspawnNotes.push(endNote);
					swagNote.tail.push(endNote);
					applyNoteOffset(endNote, lineID, noteColumn);
				}

				applyNoteOffset(swagNote, lineID, noteColumn);

				if (!noteTypes.contains(swagNote.noteType))
					noteTypes.push(swagNote.noteType);

				oldNote = swagNote;
			}
		}

		if (ghostNotesCaught > 0)
			unspawnNotes = [for (n in unspawnNotes) if (!removedNotes.exists(n)) n];

		unspawnNotes.sort(PlayState.sortByTime);
		return noteTypes;
	}

	inline function applyNoteOffset(note:Note, lineID:Int, column:Int):Void
	{
		if (lineID == 1)
			note.x += FlxG.width / 2;
		else if (lineID == 0 && ClientPrefs.data.middleScroll)
		{
			note.x += 310;
			if (column > 1) note.x += FlxG.width / 2 + 25;
		}
	}

	public function resizeByRatio(ratio:Float):Void
	{
		for (note in notes.members)
			if (note != null) note.resizeByRatio(ratio);
		for (note in unspawnNotes)
			if (note != null) note.resizeByRatio(ratio);
	}

	public function spawnUpcoming(songPos:Float, songSpeed:Float, playbackRate:Float, onSpawn:Note->Void):Void
	{
		var len:Int = unspawnNotes.length;
		if (len == 0) return;

		var minLineSpeed:Float = songSpeed > 0 ? songSpeed : 1.0;
		for (line in strumLines)
			if (line != null && line.scrollSpeed != null && line.scrollSpeed > 0 && line.scrollSpeed < minLineSpeed)
				minLineSpeed = line.scrollSpeed;

		var minEffective:Float=Math.min(minLineSpeed,1.0)*Math.min(Note.minMultSpeed,1.0);
		var baseTime:Float = spawnTime * playbackRate;
		var maxScanTime:Float = (minEffective < 1.0) ? (baseTime / minEffective) : baseTime;

		var i:Int = 0;
		var writeIdx:Int = 0;
		while (i < len)
		{
			var dunceNote = unspawnNotes[i];
			if (dunceNote == null)
			{
				i++;
				continue;
			}

			var line = getStrumLine(dunceNote);
			var lineSpeed = (line != null && line.scrollSpeed != null) ? line.scrollSpeed : songSpeed;
			var time:Float = baseTime;
			if (lineSpeed > 0 && lineSpeed < 1) time /= lineSpeed;
			if (dunceNote.multSpeed > 0 && dunceNote.multSpeed < 1) time /= dunceNote.multSpeed;

			var diff:Float = dunceNote.strumTime - songPos;
			if (diff < time)
			{
				_spawnedBatch.push(dunceNote);
			}
			else
			{
				if (diff >= maxScanTime)
				{
					if (writeIdx == 0)
					{
						if (i > 0) unspawnNotes.splice(0, i);
						writeIdx = unspawnNotes.length;
					}
					else
					{
						unspawnNotes[writeIdx++] = dunceNote;
						i++;
						if (writeIdx != i)
						{
							while (i < len)
								unspawnNotes[writeIdx++] = unspawnNotes[i++];
						}
						else
							writeIdx = len;
					}
					break;
				}
				unspawnNotes[writeIdx++] = dunceNote;
			}
			i++;
		}

		if (writeIdx != unspawnNotes.length)
			unspawnNotes.resize(writeIdx);

		var batchLen:Int = _spawnedBatch.length;
		if (batchLen > 0)
		{
			for (b in 0...batchLen)
			{
				var dunceNote = _spawnedBatch[b];
				notes.insert(0,dunceNote);
				dunceNote._activeIndex=0;
				dunceNote.spawned=true;
				onSpawn(dunceNote);
			}
			_spawnedBatch.resize(0);
		}
	}

	function syncNoteScale(note:Note, line:StrumLine, strum:StrumNote):Void
	{
		var ratio = line.scaleMult / note.lineScale;
		note.lineScale = line.scaleMult;

		note.scale.x *= ratio;
		if (!note.isSustainNote || note.isSustainEnd)
			note.scale.y *= ratio;

		note.updateHitbox();
		note.offsetX = (strum.width - note.width) * 0.5;
	}

	public function updateNotes(
		startedCountdown:Bool,
		fakeCrochet:Float,
		songSpeed:Float,
		playbackRate:Float,
		noteKillOffset:Float,
		cpuControlled:Bool,
		endingSong:Bool,
		onGoodHit:Note->Void,
		onOppHit:Note->Void,
		onMiss:Note->Void
	):Void
	{
		if (notes.length <= 0) return;

		if (!startedCountdown)
		{
			for (daNote in notes.members)
			{
				if (daNote != null && daNote.alive)
				{
					daNote.canBeHit = false;
					daNote.wasGoodHit = false;
				}
			}
			return;
		}

		var invPlayback = 1.0 / playbackRate;
		var mems = notes.members;
		var i = 0;
		while (i < mems.length)
		{
			var daNote = mems[i];
			if (daNote == null)
			{
				i++;
				continue;
			}

			var line = getStrumLine(daNote);
			var strum = line != null ? line.getStrum(daNote.noteData) : null;
			if (strum == null)
			{
				i++;
				continue;
			}
			if (daNote.lineScale != line.scaleMult)
				syncNoteScale(daNote, line, strum);

			var lineSpeed = line.scrollSpeed != null ? line.scrollSpeed : songSpeed;
			var scaledSpeed = lineSpeed * invPlayback;
			daNote.followStrumNote(strum, fakeCrochet, scaledSpeed);

			var isBot = cpuControlled || line.cpuControlled;
			if (line.isPlayer)
			{
				if (isBot && !daNote.blockHit && !daNote.ignoreNote && daNote.strumTime <= Conductor.songPosition && (daNote.isSustainNote || daNote.canBeHit))
					onGoodHit(daNote);
			}
			else if (daNote.wasGoodHit && !daNote.hitByOpponent && !daNote.ignoreNote)
				onOppHit(daNote);

			if (i >= mems.length || mems[i] != daNote)
			{
				var relocated:Int = mems.indexOf(daNote);
				if (relocated < 0) continue;
				i = relocated;
			}
			if (!daNote.exists)
			{
				i++;
				continue;
			}

			if (daNote.isSustainNote && strum.sustainReduce) daNote.clipToStrumNote(strum);

			var killDelay:Float = noteKillOffset;
			if (daNote.isSustainNote && daNote.wasGoodHit)
			{
				var effSpeed:Float = scaledSpeed * daNote.multSpeed;
				if (daNote.isSustainEnd)
				{
					var capMs:Float = (effSpeed > 0.05) ? (daNote.height / (0.45 * effSpeed)) + 60.0 : noteKillOffset;
					if (capMs > killDelay) killDelay = Math.min(capMs, 2000.0);
				}
				else if (daNote.sustainStep > 0)
				{
					var bodyKill:Float = daNote.sustainStep + 50.0;
					if (bodyKill > killDelay) killDelay = Math.min(bodyKill, 2000.0);
				}
			}

			if (Conductor.songPosition - daNote.strumTime > killDelay)
			{
				if (line.isPlayer && !isBot && !daNote.ignoreNote && !endingSong && (daNote.tooLate || !daNote.wasGoodHit))
				{
					onMiss(daNote);
					var relocated:Int = mems.indexOf(daNote);
					if (relocated < 0) continue;
					i = relocated;
				}

				daNote.active = daNote.visible = false;
				invalidate(daNote);
				continue;
			}
			i++;
		}
	}

	public function resetPlayerAnims():Void
	{
		for (line in strumLines)
			if (line.isPlayer) line.resetAnims();
	}

	public function clearBefore(time:Float):Void
	{
		var writeIdx:Int = 0;
		for (j in 0...unspawnNotes.length)
		{
			var daNote = unspawnNotes[j];
			if (daNote != null && daNote.strumTime - 350 < time)
			{
				daNote.active = false;
				daNote.visible = false;
				daNote.ignoreNote = true;
				daNote.kill();
				daNote.destroy();
			}
			else
				unspawnNotes[writeIdx++] = daNote;
		}
		unspawnNotes.resize(writeIdx);

		var i = notes.members.length - 1;
		while (i >= 0)
		{
			var daNote = notes.members[i];
			if (daNote != null && daNote.strumTime - 350 < time)
			{
				daNote.active = false;
				daNote.visible = false;
				daNote.ignoreNote = true;
				invalidate(daNote);
			}
			--i;
		}
	}

	public function killAll():Void
	{
		var mems = notes.members;
		var i = mems.length - 1;
		while (i >= 0)
		{
			var daNote = mems[i];
			if (daNote != null)
			{
				daNote.active = false;
				daNote.visible = false;
				daNote.kill();
				daNote._activeIndex = -1;
				daNote.destroy();
			}
			--i;
		}
		mems.resize(0);
		@:privateAccess notes.length = 0;

		for (n in unspawnNotes)
			if (n != null) n.destroy();
		unspawnNotes.resize(0);
		_spawnedBatch.resize(0);
	}

	public function invalidate(note:Note):Void
	{
		if (note == null) return;
		note.kill();
		notes.remove(note, true);
		note._activeIndex = -1;
		note.destroy();
	}

	public function sortByY(downScroll:Bool):Void
	{
		if (notes.members.length < 2) return;
		notes.sort(FlxSort.byY, downScroll ? FlxSort.ASCENDING : FlxSort.DESCENDING);
	}

	public function precacheSplash():Void
	{
		for (i in 0...4)
		{
			var splash = new NoteSplash();
			grpNoteSplashes.add(splash);
			splash.kill();
		}
	}

	public function spawnSplashOnNote(note:Note):Void
	{
		if (note == null) return;
		var line = getStrumLine(note);
		if (line == null || !line.visible) return;
		var strum = line.getStrum(note.noteData);
		if (strum != null)
			spawnSplash(strum.x, strum.y, note.noteData, note, strum, line.scaleMult);
	}

	public function spawnSplash(x:Float = 0, y:Float = 0, ?data:Int = 0, ?note:Note, ?strum:StrumNote, lineScale:Float = 1):Void
	{
		var splashData = (note != null && note.hasCustomSplashData()) ? note.noteSplashData : null;
		if (splashData != null && splashData.disabled) return;
		var targetAlpha:Float = (splashData != null) ? splashData.a : ClientPrefs.data.splashAlpha;
		if (targetAlpha <= 0) return;

		var splash = grpNoteSplashes.recycle(NoteSplash);
		splash.lineScale = lineScale;
		splash.babyArrow = strum;
		splash.spawnSplashNote(x, y, data, note);
	}

	public function strumPlayAnim(isDad:Bool, id:Int, time:Float, ?lineID:Int):Void
	{
		var line = (lineID != null && strumLines[lineID] != null) ? strumLines[lineID] : (isDad ? opponentLine : playerLine);
		line.playAnim(id, time);
	}

	override public function destroy():Void
	{
		killAll();
		_susNoShader.resize(0);
		_susOther.resize(0);
		_headNoShader.resize(0);
		_headOther.resize(0);
		for (b in _susBuckets) b.resize(0);
		for (b in _headBuckets) b.resize(0);

		for (line in strumLines)
		{
			if (line == null) continue;
			line.strums.clear();
			line.strums.destroy();
			line.characters = null;
		}
		strumLines = [];
		opponentLine = null;
		playerLine = null;
		super.destroy();
	}
}