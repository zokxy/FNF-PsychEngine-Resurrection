package states.play;

import backend.Rating;
import flixel.graphics.FlxGraphic;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.input.keyboard.FlxKey;
import flixel.util.FlxSort;
import objects.Note;
import states.PlayState;

using StringTools;

class PopUpSprite extends FlxSprite
{
	public var fadeDelay:Float = 0;
	public var fadeDuration:Float = 0.2;
	public var fadeElapsed:Float = 0;
	public var fading:Bool = false;

	public function startFade(delay:Float, duration:Float):Void
	{
		fadeDelay = delay;
		fadeDuration = duration > 0 ? duration : 0.001;
		fadeElapsed = 0;
		fading = true;
	}

	override public function update(elapsed:Float):Void
	{
		super.update(elapsed);
		if (!fading) return;

		if (fadeDelay > 0)
		{
			fadeDelay -= elapsed;
			if (fadeDelay > 0) return;
			fadeElapsed = -fadeDelay;
			fadeDelay = 0;
		}
		else
			fadeElapsed += elapsed;

		if (fadeElapsed >= fadeDuration)
		{
			alpha = 0;
			fading = false;
			kill();
		}
		else
			alpha = 1.0 - (fadeElapsed / fadeDuration);
	}

	override public function kill():Void
	{
		fading = false;
		super.kill();
	}
}

class JudgementSystem extends FlxSpriteGroup
{
	public var ratingsData:Array<Rating> = Rating.loadDefault();

	public var songScore:Int = 0;
	public var songHits:Int = 0;
	public var songMisses:Int = 0;
	public var combo:Int = 0;
	public var totalPlayed:Int = 0;
	public var totalNotesHit:Float = 0.0;

	public var ratingName:String = '?';
	public var ratingPercent:Float = 0;
	public var ratingFC:String = '';

	public var showCombo:Bool = false;
	public var showComboNum:Bool = true;
	public var showRating:Bool = true;

	public var strumsBlocked:Array<Bool> = [];
	public var keysArray:Array<String> = ['note_left', 'note_down', 'note_up', 'note_right'];

	var _cachedStageUI:String = null;
	var _ratingGraphics:Map<String, FlxGraphic> = new Map();
	var _numGraphics:Array<FlxGraphic> = [];
	var _comboGraphic:FlxGraphic = null;
	var _digitsBuf:Array<Int> = [];

	static function createPopUpSprite():FlxSprite
		return new PopUpSprite();

	public function new()
	{
		super();
	}

	public function cachePopUps():Void
	{
		var uiFolder:String = PlayState.stageUI != "normal" ? PlayState.uiPrefix + "UI/" : "";
		var postfix:String = PlayState.uiPostfix;
		_cachedStageUI = PlayState.stageUI;

		_ratingGraphics.clear();
		for (rating in ratingsData)
		{
			var gfx:FlxGraphic = Paths.image(uiFolder + rating.image + postfix);
			if (gfx != null) _ratingGraphics.set(rating.image, gfx);
		}

		_numGraphics.resize(10);
		for (i in 0...10)
			_numGraphics[i] = Paths.image(uiFolder + 'num' + i + postfix);

		_comboGraphic = Paths.image(uiFolder + 'combo' + postfix);
	}

	function acquirePopUp(graphic:FlxGraphic,antialias:Bool):PopUpSprite
	{
		var spr:PopUpSprite=cast recycle(null,createPopUpSprite);
		if(ClientPrefs.data.comboStacking && members.length>1 && members[members.length-1]!=spr)
		{
			remove(spr,true);
			add(spr);
		}
		spr.cameras=_cameras;
		spr.scrollFactor.copyFrom(scrollFactor);
		spr.fading=false;
		spr.scale.set(1,1);
		if(graphic!=null)
		{
			if(spr.graphic!=graphic) spr.loadGraphic(graphic);
			spr.updateHitbox();
		}
		spr.alpha=alpha;
		spr.angle=0;
		spr.velocity.set(0,0);
		spr.acceleration.set(0,0);
		spr.antialiasing=antialias;
		spr.visible=!ClientPrefs.data.hideHud;
		return spr;
	}

	public function popUpScore(note:Note, playbackRate:Float, cpuControlled:Bool, onSplash:Note->Void, onRecalc:Void->Void):Void
	{
		var noteDiff = Math.abs(note.strumTime - Conductor.songPosition + ClientPrefs.data.ratingOffset);

		if (!ClientPrefs.data.comboStacking && members.length > 0)
		{
			for (spr in members)
			{
				if (spr != null && spr.alive)
					spr.kill();
			}
		}

		var daRating = Conductor.judgeNote(ratingsData, noteDiff / playbackRate);

		note.ratingMod = daRating.ratingMod;
		note.rating = daRating.name;

		if (daRating.noteSplash && (!note.hasCustomSplashData() || !note.noteSplashData.disabled))
			onSplash(note);

		if (!cpuControlled)
		{
			songScore += daRating.score;
			if (!note.ratingDisabled)
			{
				daRating.hits++;
				totalNotesHit += daRating.ratingMod;
				songHits++;
				totalPlayed++;
				onRecalc();
			}
		}

		spawnPopUpSprites(daRating, playbackRate);
	}

	function spawnPopUpSprites(daRating:Rating, playbackRate:Float):Void
	{
		var groupX:Float = this.x;
		var groupY:Float = this.y;

		if (_cachedStageUI != PlayState.stageUI || _numGraphics.length < 10)
			cachePopUps();

		var placement:Float = FlxG.width * 0.35;
		var isPixel:Bool = PlayState.isPixelStage;
		var antialias:Bool = PlayState.stageUI != "normal" ? !isPixel : ClientPrefs.data.antialiasing;
		var invRate:Float = playbackRate > 0 ? (1.0 / playbackRate) : 1.0;
		var rateSq:Float = playbackRate * playbackRate;
		var fadeDur:Float = 0.2 * invRate;
		var comboOffset = ClientPrefs.data.comboOffset;

		var ratingGfx:FlxGraphic = _ratingGraphics.get(daRating.image);
		if (ratingGfx == null)
		{
			var uiFolder:String = PlayState.stageUI != "normal" ? PlayState.uiPrefix + "UI/" : "";
			ratingGfx = Paths.image(uiFolder + daRating.image + PlayState.uiPostfix);
			if (ratingGfx != null) _ratingGraphics.set(daRating.image, ratingGfx);
		}

		var rating:PopUpSprite = acquirePopUp(ratingGfx, antialias);
		rating.screenCenter();
		rating.x = groupX + placement - 40 + comboOffset[0];
		rating.y += groupY - 60 - comboOffset[1];
		rating.acceleration.y = 550 * rateSq;
		rating.velocity.y = -FlxG.random.int(140, 175) * playbackRate;
		rating.velocity.x = -FlxG.random.int(0, 10) * playbackRate;
		rating.visible = !ClientPrefs.data.hideHud && showRating;

		if (!isPixel)
			rating.setGraphicSize(Std.int(rating.width * 0.7));
		else
			rating.setGraphicSize(Std.int(rating.width * PlayState.daPixelZoom * 0.85));
		rating.updateHitbox();
		rating.startFade(Conductor.crochet * 0.001 * invRate, fadeDur);

		var xThing:Float = 0.0;
		if (showComboNum)
		{
			_digitsBuf.resize(0);
			var n:Int = combo < 0 ? 0 : combo;
			do
			{
				_digitsBuf.push(n % 10);
				n = Std.int(n / 10);
			}
			while (n > 0);
			while (_digitsBuf.length < 3)
				_digitsBuf.push(0);

			var digitCount:Int = _digitsBuf.length;
			var numDelay:Float = Conductor.crochet * 0.002 * invRate;
			for (i in 0...digitCount)
			{
				var digit:Int = _digitsBuf[digitCount - 1 - i];
				var numScore:PopUpSprite = acquirePopUp(_numGraphics[digit], antialias);
				numScore.screenCenter();
				numScore.x = groupX + placement + (43 * i) - 90 + comboOffset[2];
				numScore.y += groupY + 80 - comboOffset[3];

				if (!isPixel) numScore.setGraphicSize(Std.int(numScore.width * 0.5));
				else numScore.setGraphicSize(Std.int(numScore.width * PlayState.daPixelZoom));
				numScore.updateHitbox();

				numScore.acceleration.y = FlxG.random.int(200, 300) * rateSq;
				numScore.velocity.y = -FlxG.random.int(140, 160) * playbackRate;
				numScore.velocity.x = FlxG.random.float(-5, 5) * playbackRate;
				numScore.startFade(numDelay, fadeDur);

				if (numScore.x > xThing) xThing = numScore.x;
			}
		}

		if (showCombo)
		{
			var comboSpr:PopUpSprite = acquirePopUp(_comboGraphic, antialias);
			comboSpr.screenCenter();
			comboSpr.x = xThing > 0 ? xThing + 50 : (groupX + placement + comboOffset[0]);
			comboSpr.y += groupY + 60 - comboOffset[1];
			comboSpr.acceleration.y = FlxG.random.int(200, 300) * rateSq;
			comboSpr.velocity.y = -FlxG.random.int(140, 160) * playbackRate;
			comboSpr.velocity.x = FlxG.random.int(1, 10) * playbackRate;

			if (!isPixel)
				comboSpr.setGraphicSize(Std.int(comboSpr.width * 0.7));
			else
				comboSpr.setGraphicSize(Std.int(comboSpr.width * PlayState.daPixelZoom * 0.85));
			comboSpr.updateHitbox();
			comboSpr.startFade(Conductor.crochet * 0.002 * invRate, fadeDur);
		}
	}

	override function destroy():Void
	{
		for (spr in members)
			if (spr != null) FlxTween.cancelTweensOf(spr);
		_ratingGraphics.clear();
		_numGraphics.resize(0);
		_digitsBuf.resize(0);
		_comboGraphic = null;
		_cachedStageUI = null;
		super.destroy();
	}

	public function recalculate():Void
	{
		ratingName = '?';
		if (totalPlayed == 0) return;

		ratingPercent = Math.min(1, Math.max(0, totalNotesHit / totalPlayed));
		var stuff = PlayState.ratingStuff;
		ratingName = stuff[stuff.length - 1][0];
		if (ratingPercent < 1)
		{
			for (i in 0...stuff.length - 1)
			{
				if (ratingPercent < stuff[i][1])
				{
					ratingName = stuff[i][0];
					break;
				}
			}
		}
	}

	public function calcFullCombo():Void
	{
		var sicks = ratingsData[0].hits;
		var goods = ratingsData[1].hits;
		var bads = ratingsData[2].hits;
		var shits = ratingsData[3].hits;

		ratingFC = "";
		if (songMisses == 0)
		{
			if (bads > 0 || shits > 0) ratingFC = 'FC';
			else if (goods > 0) ratingFC = 'GFC';
			else if (sicks > 0) ratingFC = 'SFC';
		}
		else
		{
			ratingFC = (songMisses < 10) ? 'SDCB' : 'Clear';
		}
	}

	public function formatScoreText(instakillOnMiss:Bool):String
	{
		var str = Language.getPhrase('rating_$ratingName', ratingName);
		if (totalPlayed != 0)
		{
			var percent = CoolUtil.floorDecimal(ratingPercent * 100, 2);
			str += ' (${percent}%) - ' + Language.getPhrase(ratingFC);
		}

		if (!instakillOnMiss)
			return Language.getPhrase('score_text', 'Score: {1} | Misses: {2} | Rating: {3}', [songScore, songMisses, str]);
		return Language.getPhrase('score_text_instakill', 'Score: {1} | Rating: {2}', [songScore, str]);
	}

	public function findHitNote(notes:FlxTypedGroup<Note>, key:Int, onInvalidate:Note->Void, ?canHitNote:Note->Bool):Note
	{
		if (strumsBlocked[key] == true) return null;

		var members = notes.members;
		var first:Note = null;

		for (i in 0...members.length)
		{
			var n = members[i];
			if (n == null || n.isSustainNote || n.noteData != key || !n.canBeHit || !n.mustPress || n.tooLate || n.wasGoodHit || n.blockHit)
				continue;
			if (canHitNote != null && !canHitNote(n))
				continue;

			if (first == null || sortHitNotes(n, first) < 0)
				first = n;
		}

		if (first == null) return null;

		var i:Int = members.length - 1;
		while (i >= 0)
		{
			var n = members[i];
			if (n != null && n != first && !n.isSustainNote && n.noteData == key && n.strumLineID == first.strumLineID && n.canBeHit && n.mustPress && !n.tooLate && !n.wasGoodHit && !n.blockHit
				&& Math.abs(n.strumTime - first.strumTime) < 1.0 && (canHitNote == null || canHitNote(n)))
			{
				onInvalidate(n);
			}
			i--;
			if (i >= members.length) i = members.length - 1;
		}

		return first;
	}

	public function checkSustainHolds(notes:FlxTypedGroup<Note>,holdArray:Array<Bool>,guitarHeroSustains:Bool,onHit:Note->Void,?canHitNote:Note->Bool):Void
	{
		if(notes.length<=0) return;
		var members=notes.members;
		var songPos=Conductor.songPosition;
		var safeZone=Conductor.safeZoneOffset;

		var i=0;
		while(i<members.length)
		{
			var n=members[i];
			if(n==null || !n.isSustainNote || !n.mustPress || n.tooLate || n.wasGoodHit || n.blockHit || n.ignoreNote)
			{
				i++;
				continue;
			}

			var col=n.noteData;
			if(col<0 || col>=holdArray.length || !holdArray[col] || strumsBlocked[col]==true)
			{
				i++;
				continue;
			}

			var inWindow=n.canBeHit || (n.strumTime<=songPos && n.strumTime>songPos-safeZone*n.lateHitMult);
			if(!inWindow || (guitarHeroSustains && (n.parent==null || !n.parent.wasGoodHit || n.parent.missed)) || (canHitNote!=null && !canHitNote(n)))
			{
				i++;
				continue;
			}

			onHit(n);
			if(i<members.length && members[i]==n) i++;
			else
			{
				var idx=members.indexOf(n);
				if(idx>=0) i=idx+1;
			}
		}
	}

	public static function sortHitNotes(a:Note, b:Note):Int
	{
		if (a.lowPriority && !b.lowPriority) return 1;
		if (!a.lowPriority && b.lowPriority) return -1;
		return FlxSort.byValues(FlxSort.ASCENDING, a.strumTime, b.strumTime);
	}

	public static function getKeyFromEvent(arr:Array<String>, key:FlxKey):Int
	{
		if (key != NONE)
		{
			for (i in 0...arr.length)
			{
				var note = Controls.instance.keyboardBinds[arr[i]];
				if (note == null) continue;
				for (noteKey in note)
					if (key == noteKey) return i;
			}
		}
		return -1;
	}
}