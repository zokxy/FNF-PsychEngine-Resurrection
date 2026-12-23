package states.play;

import flixel.text.FlxText.FlxTextFormat;
import flixel.util.FlxStringUtil;
import objects.Bar;
import objects.Character;
import objects.HealthIcon;
import states.PlayState;

using StringTools;

class PlayHUD extends FlxSpriteGroup
{
	static inline var SCORE_UPDATE_INTERVAL:Float = 0.06;

	public var healthBar:Bar;
	public var timeBar:Bar;
	public var timeTxt:FlxText;
	public var scoreTxt:FlxText;
	public var botplayTxt:FlxText;
	public var iconP1:HealthIcon;
	public var iconP2:HealthIcon;

	public var songPercent:Float = 0;
	public var botplaySine:Float = 0;
	public var scoreTxtTween:FlxTween;

	var _lastTimeSeconds:Int = -1;
	var _lastScoreStr:String = '';
	var _timeBarTween:FlxTween;
	var _timeTxtTween:FlxTween;

	var _scoreDirty:Bool = false;
	var _scoreThrottle:Float = 0;
	var _pendingScore:Int = 0;
	var _pendingMisses:Int = 0;
	var _pendingAcc:Float = 0;
	var _pendingFc:String = '';
	var _pendingRating:String = '?';
	var _pendingInstakill:Bool = false;
	var _lastAppliedMisses:Int = -1;
	var _lastAppliedFc:String = '';
	var _lastAppliedRating:String = '';

	var _scoreBopping:Bool = false;
	var _lastBarCenter:Float = Math.NaN;
	var _lastIcon1Scale:Float = -1;
	var _lastIcon2Scale:Float = -1;

	static var _fcFormats:Map<String, FlxTextFormat>;
	static var _defaultFcFormat:FlxTextFormat;

	public function new(bf:Character, dad:Character, songTitle:String, getHealth:Void->Float, isBotplay:Bool)
	{
		super();

		if (_fcFormats == null)
		{
			_fcFormats = [
				'SFC' => new FlxTextFormat(FlxColor.CYAN),
				'GFC' => new FlxTextFormat(FlxColor.ORANGE),
				'FC' => new FlxTextFormat(FlxColor.LIME),
				'SDCB' => new FlxTextFormat(FlxColor.RED)
			];
			_defaultFcFormat = new FlxTextFormat(FlxColor.GRAY);
		}

		var showTime = ClientPrefs.data.timeBarType != 'Disabled';
		timeTxt = new FlxText(PlayState.STRUM_X + (FlxG.width / 2) - 248, 19, 400, "", 32);
		timeTxt.setFormat(Paths.font("vcr.ttf"), 32, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		timeTxt.scrollFactor.set();
		timeTxt.alpha = 0;
		timeTxt.borderSize = 2;
		timeTxt.visible = showTime;
		if (ClientPrefs.data.downScroll) timeTxt.y = FlxG.height - 44;
		if (ClientPrefs.data.timeBarType == 'Song Name') timeTxt.text = songTitle;

		timeBar = new Bar(0, timeTxt.y + (timeTxt.height / 4), 'timeBar', function() return songPercent, 0, 1);
		timeBar.scrollFactor.set();
		timeBar.screenCenter(X);
		timeBar.alpha = 0;
		timeBar.visible = showTime;
		add(timeBar);
		add(timeTxt);

		if (ClientPrefs.data.timeBarType == 'Song Name')
		{
			timeTxt.size = 24;
			timeTxt.y += 3;
		}

		healthBar = new Bar(0, FlxG.height * (!ClientPrefs.data.downScroll ? 0.89 : 0.11), 'healthBar', getHealth, 0, 2);
		healthBar.screenCenter(X);
		healthBar.leftToRight = false;
		healthBar.scrollFactor.set();
		healthBar.visible = !ClientPrefs.data.hideHud;
		healthBar.alpha = ClientPrefs.data.healthBarAlpha;
		reloadHealthBarColors(dad, bf);
		add(healthBar);

		iconP1 = new HealthIcon(bf.healthIcon, true);
		iconP1.y = healthBar.y - 75;
		iconP1.visible = !ClientPrefs.data.hideHud;
		iconP1.alpha = ClientPrefs.data.healthBarAlpha;
		add(iconP1);

		iconP2 = new HealthIcon(dad.healthIcon, false);
		iconP2.y = healthBar.y - 75;
		iconP2.visible = !ClientPrefs.data.hideHud;
		iconP2.alpha = ClientPrefs.data.healthBarAlpha;
		add(iconP2);

		scoreTxt = new FlxText(0, healthBar.y + 38, FlxG.width, "", 20);
		scoreTxt.setFormat(Paths.font("fredoka.ttf"), 20, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		scoreTxt.scrollFactor.set();
		scoreTxt.borderSize = 2.5;
		scoreTxt.borderQuality = 1;
		scoreTxt.visible = !ClientPrefs.data.hideHud;
		add(scoreTxt);

		botplayTxt = new FlxText(400, healthBar.y - 90, FlxG.width - 800, Language.getPhrase("Botplay").toUpperCase(), 32);
		botplayTxt.setFormat(Paths.font("vcr.ttf"), 32, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		botplayTxt.scrollFactor.set();
		botplayTxt.borderSize = 1.25;
		botplayTxt.visible = isBotplay;
		add(botplayTxt);
		if (ClientPrefs.data.downScroll)
			botplayTxt.y = healthBar.y + 70;
	}

	override public function update(elapsed:Float):Void
	{
		if (_scoreThrottle > 0)
			_scoreThrottle -= elapsed;

		if (_scoreDirty && _scoreThrottle <= 0)
		{
			flushScoreDisplay();
			_scoreThrottle = SCORE_UPDATE_INTERVAL;
		}

		if (_scoreBopping && scoreTxtTween == null)
		{
			var nextScale:Float = CoolUtil.expLerp(scoreTxt.scale.x, 1, 14, elapsed);
			if (Math.abs(nextScale - 1) < 0.001)
			{
				scoreTxt.scale.set(1, 1);
				_scoreBopping = false;
			}
			else
				scoreTxt.scale.set(nextScale, nextScale);
		}

		super.update(elapsed);
	}

	public function setScoreDisplay(score:Int, misses:Int, accuracy:Float, fc:String, ratingName:String, instakill:Bool = false):Void
	{
		_pendingScore = score;
		_pendingMisses = misses;
		_pendingAcc = accuracy;
		_pendingFc = fc != null ? fc : '';
		_pendingRating = ratingName != null ? ratingName : '?';
		_pendingInstakill = instakill;

		var immediate:Bool = (_lastScoreStr.length == 0)
			|| (_scoreThrottle <= 0)
			|| (_pendingMisses != _lastAppliedMisses)
			|| (_pendingFc != _lastAppliedFc)
			|| (_pendingRating != _lastAppliedRating);

		if (immediate)
		{
			flushScoreDisplay();
			_scoreThrottle = SCORE_UPDATE_INTERVAL;
		}
		else
			_scoreDirty = true;
	}

	function flushScoreDisplay():Void
	{
		_scoreDirty = false;
		_lastAppliedMisses = _pendingMisses;
		_lastAppliedFc = _pendingFc;
		_lastAppliedRating = _pendingRating;

		var scoreStr = formatNumber(_pendingScore);
		var missesPart = _pendingInstakill ? '' : ' • MISSES: $_pendingMisses';

		if (_pendingRating == '?')
		{
			var nextText = 'SCORE: $scoreStr$missesPart • ACCURACY: ?';
			if (nextText == _lastScoreStr) return;
			_lastScoreStr = nextText;
			scoreTxt.clearFormats();
			scoreTxt.text = nextText;
			return;
		}

		var acc = CoolUtil.floorDecimal(_pendingAcc * 100, 2);
		if (_pendingFc.length < 1)
		{
			var nextText = 'SCORE: $scoreStr$missesPart • ACCURACY: $acc%';
			if (nextText == _lastScoreStr) return;
			_lastScoreStr = nextText;
			scoreTxt.clearFormats();
			scoreTxt.text = nextText;
			return;
		}

		var prefix = 'SCORE: $scoreStr$missesPart • ACCURACY: $acc% [';
		var nextText = '$prefix$_pendingFc]';
		if (nextText == _lastScoreStr) return;
		_lastScoreStr = nextText;

		var fmt = _fcFormats.get(_pendingFc);
		if (fmt == null) fmt = _defaultFcFormat;
		scoreTxt.clearFormats();
		scoreTxt.text = nextText;
		scoreTxt.addFormat(fmt, prefix.length, prefix.length + _pendingFc.length);
	}

	static function formatNumber(v:Int):String
	{
		if (v > -1000 && v < 1000) return Std.string(v);
		var raw:String = Std.string(v);
		var neg:Bool = raw.fastCodeAt(0) == 45;
		var start:Int = neg ? 1 : 0;
		var len:Int = raw.length - start;
		var buf = new StringBuf();
		if (neg) buf.addChar(45);
		for (i in 0...len)
		{
			if (i > 0 && (len - i) % 3 == 0) buf.addChar(44);
			buf.addChar(raw.fastCodeAt(start + i));
		}
		return buf.toString();
	}

	public function reloadHealthBarColors(dad:Character, bf:Character):Void
	{
		healthBar.setColors(
			FlxColor.fromRGB(dad.healthColorArray[0], dad.healthColorArray[1], dad.healthColorArray[2]),
			FlxColor.fromRGB(bf.healthColorArray[0], bf.healthColorArray[1], bf.healthColorArray[2])
		);
	}

	public function fadeInTime():Void
	{
		if (!timeBar.visible) return;
		if (_timeBarTween != null) _timeBarTween.cancel();
		if (_timeTxtTween != null) _timeTxtTween.cancel();
		_timeBarTween = FlxTween.tween(timeBar, {alpha: 1}, 0.5, {
			ease: FlxEase.circOut,
			onComplete: function(_) _timeBarTween = null
		});
		_timeTxtTween = FlxTween.tween(timeTxt, {alpha: 1}, 0.5, {
			ease: FlxEase.circOut,
			onComplete: function(_) _timeTxtTween = null
		});
	}

	public function updateTime(songPos:Float, songLength:Float):Void
	{
		var curTime = Math.max(0, songPos - ClientPrefs.data.noteOffset);
		songPercent = (songLength > 0) ? FlxMath.bound(curTime / songLength, 0, 1) : 0;

		if (!timeTxt.visible || ClientPrefs.data.timeBarType == 'Song Name') return;

		var songCalc = (ClientPrefs.data.timeBarType == 'Time Elapsed') ? curTime : (songLength - curTime);
		var secondsTotal = Math.floor(songCalc / 1000);
		if (secondsTotal < 0) secondsTotal = 0;

		if (secondsTotal != _lastTimeSeconds)
		{
			_lastTimeSeconds = secondsTotal;
			timeTxt.text = FlxStringUtil.formatTime(secondsTotal, false);
		}
	}

	public function updateBotplay(elapsed:Float):Void
	{
		if (!botplayTxt.visible) return;
		botplaySine = (botplaySine + 180 * elapsed) % 360;
		botplayTxt.alpha = 1 - Math.sin((Math.PI * botplaySine) / 180);
	}

	public function bopScore():Void
	{
		if (!ClientPrefs.data.scoreZoom) return;
		if (scoreTxtTween != null)
		{
			scoreTxtTween.cancel();
			scoreTxtTween = null;
		}
		scoreTxt.scale.set(1.05, 1.05);
		_scoreBopping = true;
	}

	public function bopIcons():Void
	{
		iconP1.scale.set(1.2, 1.2);
		iconP2.scale.set(1.2, 1.2);
		iconP1.updateHitbox();
		iconP2.updateHitbox();
	}

	public function updateIconsScale(elapsed:Float, playbackRate:Float):Void
	{
		if (iconP1.scale.x != 1)
		{
			var mult = CoolUtil.expLerp(iconP1.scale.x, 1, 9 * playbackRate, elapsed);
			if (Math.abs(mult - 1) < 0.001) mult = 1;
			iconP1.scale.set(mult, mult);
			iconP1.updateHitbox();
		}
		if (iconP2.scale.x != 1)
		{
			var mult = CoolUtil.expLerp(iconP2.scale.x, 1, 9 * playbackRate, elapsed);
			if (Math.abs(mult - 1) < 0.001) mult = 1;
			iconP2.scale.set(mult, mult);
			iconP2.updateHitbox();
		}
	}

	public function updateIconsPosition():Void
	{
		var center:Float = healthBar.barCenter;
		var s1:Float = iconP1.scale.x;
		var s2:Float = iconP2.scale.x;
		if (center == _lastBarCenter && s1 == _lastIcon1Scale && s2 == _lastIcon2Scale)
			return;

		_lastBarCenter = center;
		_lastIcon1Scale = s1;
		_lastIcon2Scale = s2;

		var iconOffset = 26;
		iconP1.x = center + (150 * s1 - 150) * 0.5 - iconOffset;
		iconP2.x = center - (150 * s2) * 0.5 - iconOffset * 2;
	}

	public function updateHealth():Void
	{
		if (!healthBar.enabled || healthBar.valueFunction == null) return;
		var target = FlxMath.remapToRange(
			FlxMath.bound(healthBar.valueFunction(), healthBar.bounds.min, healthBar.bounds.max),
			healthBar.bounds.min, healthBar.bounds.max, 0, 100
		);
		if (healthBar.percent == target) return;

		healthBar.percent = target;

		if (iconP1.animation.curAnim != null)
			iconP1.animation.curAnim.curFrame = (healthBar.percent < 20) ? 1 : 0;
		if (iconP2.animation.curAnim != null)
			iconP2.animation.curAnim.curFrame = (healthBar.percent > 80) ? 1 : 0;
	}

	override public function destroy():Void
	{
		if (scoreTxtTween != null)
		{
			scoreTxtTween.cancel();
			scoreTxtTween = null;
		}
		if (_timeBarTween != null)
		{
			_timeBarTween.cancel();
			_timeBarTween = null;
		}
		if (_timeTxtTween != null)
		{
			_timeTxtTween.cancel();
			_timeTxtTween = null;
		}
		super.destroy();
	}
}