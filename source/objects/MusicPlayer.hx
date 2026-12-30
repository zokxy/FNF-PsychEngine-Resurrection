package objects;

import flixel.group.FlxGroup;
import flixel.ui.FlxBar;
import flixel.util.FlxStringUtil;

import states.FreeplayState;

@:access(states.FreeplayState)
class MusicPlayer extends FlxGroup
{
	public var instance:FreeplayState;
	public var controls:Controls;

	public var playing(get, never):Bool;

	public var playingMusic:Bool = false;
	public var curTime:Float = 0;

	var songBG:FlxSprite;
	var songTxt:FlxText;
	var timeTxt:FlxText;
	var progressBar:FlxBar;
	var playbackBG:FlxSprite;
	var playbackSymbols:Array<FlxText> = [];
	var playbackTxt:FlxText;

	var wasPlaying:Bool = false;
	var _scrubbingMouse:Bool = false;
	var _resyncCooldown:Float = 0;

	var holdPitchTime:Float = 0;
	var _pitchRepeatTimer:Float = 0;
	var playbackRate(default, set):Float = 1;

	var _lastSongLabel:String = '';
	var _lastTimeSec:Int = -1;
	var _lastLenSec:Int = -1;
	var _lastRateInt:Int = -1;
	var _needReposition:Bool = true;

	public function new(instance:FreeplayState)
	{
		super();

		this.instance = instance;
		this.controls = instance.controls;

		var xPos:Float = FlxG.width * 0.7;

		songBG = new FlxSprite(xPos - 6, 0).makeGraphic(1, 100, 0xFF000000);
		songBG.alpha = 0.6;
		songBG.active = false;
		add(songBG);

		playbackBG = new FlxSprite(xPos - 6, 0).makeGraphic(1, 100, 0xFF000000);
		playbackBG.alpha = 0.6;
		playbackBG.active = false;
		add(playbackBG);

		songTxt = new FlxText(xPos, 5, 0, "", 32);
		songTxt.setFormat(Paths.font("vcr.ttf"), 32, FlxColor.WHITE, RIGHT);
		songTxt.active = false;
		add(songTxt);

		timeTxt = new FlxText(xPos, songTxt.y + 60, 0, "", 32);
		timeTxt.setFormat(Paths.font("vcr.ttf"), 32, FlxColor.WHITE, RIGHT);
		timeTxt.active = false;
		add(timeTxt);

		for (i in 0...2)
		{
			var text:FlxText = new FlxText();
			text.setFormat(Paths.font('vcr.ttf'), 32, FlxColor.WHITE, CENTER);
			text.text = '^';
			if (i == 1) text.flipY = true;
			text.visible = false;
			text.active = false;
			playbackSymbols.push(text);
			add(text);
		}

		progressBar = new FlxBar(xPos, songTxt.y + 44, LEFT_TO_RIGHT, 200, 6, null, "", 0, 1);
		progressBar.createFilledBar(FlxColor.WHITE, FlxColor.BLACK);
		add(progressBar);

		playbackTxt = new FlxText(FlxG.width * 0.6, 20, 0, "", 32);
		playbackTxt.setFormat(Paths.font("vcr.ttf"), 32, FlxColor.WHITE);
		playbackTxt.active = false;
		add(playbackTxt);

		switchPlayMusic();
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);

		if (!playingMusic || FlxG.sound.music == null)
			return;

		var musicLen:Float = FlxG.sound.music.length;
		var songName:String = instance.songs[FreeplayState.curSelected].songName;
		var nextSongLabel:String = (playing && !wasPlaying)
			? Language.getPhrase('musicplayer_playing', 'PLAYING: {1}', [songName])
			: Language.getPhrase('musicplayer_paused', 'PLAYING: {1} (PAUSED)', [songName]);

		if (nextSongLabel != _lastSongLabel)
		{
			_lastSongLabel = nextSongLabel;
			songTxt.text = nextSongLabel;
			_needReposition = true;
		}

		if (FlxG.mouse.deltaScreenX != 0 || FlxG.mouse.deltaScreenY != 0)
			FlxG.mouse.visible = true;

		if (FlxG.mouse.justPressed)
		{
			var mx:Float = FlxG.mouse.screenX;
			var my:Float = FlxG.mouse.screenY;

			if (mx >= progressBar.x - 4 && mx <= progressBar.x + progressBar.width + 4 && my >= progressBar.y - 10 && my <= progressBar.y + progressBar.height + 10)
			{
				_scrubbingMouse = true;
				if (playing) wasPlaying = true;
				pauseOrResume(false);
			}
			else if (playbackSymbols.length >= 2)
			{
				var upSym = playbackSymbols[0];
				var dnSym = playbackSymbols[1];
				if (mx >= upSym.x - 8 && mx <= upSym.x + upSym.width + 8 && my >= upSym.y - 4 && my <= upSym.y + upSym.height + 4)
				{
					playbackRate += 0.05;
					setPlaybackRate();
				}
				else if (mx >= dnSym.x - 8 && mx <= dnSym.x + dnSym.width + 8 && my >= dnSym.y - 4 && my <= dnSym.y + dnSym.height + 4)
				{
					playbackRate -= 0.05;
					setPlaybackRate();
				}
			}
		}

		if (_scrubbingMouse)
		{
			if (FlxG.mouse.pressed)
			{
				var ratio:Float = progressBar.width > 0 ? FlxMath.bound((FlxG.mouse.screenX - progressBar.x) / progressBar.width, 0, 1) : 0;
				curTime = ratio * musicLen;
				FlxG.sound.music.time = curTime;
				setVocalsTime(curTime);
			}
			else
			{
				_scrubbingMouse = false;
				FlxG.sound.music.time = curTime;
				setVocalsTime(curTime);
				if (wasPlaying)
				{
					pauseOrResume(true);
					wasPlaying = false;
				}
			}
		}
		else
		{
			if (controls.UI_LEFT_P || controls.UI_RIGHT_P)
			{
				if (playing) wasPlaying = true;
				pauseOrResume(false);

				curTime = FlxMath.bound(FlxG.sound.music.time + (controls.UI_LEFT_P ? -1000 : 1000), 0, musicLen);
				instance.holdTime = 0;
				FlxG.sound.music.time = curTime;
				setVocalsTime(curTime);
			}

			if (controls.UI_LEFT || controls.UI_RIGHT)
			{
				instance.holdTime += elapsed;
				if (instance.holdTime > 0.45)
				{
					curTime = FlxMath.bound(curTime + 40000 * elapsed * (controls.UI_LEFT ? -1 : 1), 0, musicLen);
					FlxG.sound.music.time = curTime;
					setVocalsTime(curTime);
				}
			}

			if (controls.UI_LEFT_R || controls.UI_RIGHT_R)
			{
				FlxG.sound.music.time = curTime;
				setVocalsTime(curTime);

				if (wasPlaying)
				{
					pauseOrResume(true);
					wasPlaying = false;
				}
			}
		}

		if (controls.UI_UP_P)
		{
			holdPitchTime = 0;
			_pitchRepeatTimer = 0;
			playbackRate += 0.05;
			setPlaybackRate();
		}
		else if (controls.UI_DOWN_P)
		{
			holdPitchTime = 0;
			_pitchRepeatTimer = 0;
			playbackRate -= 0.05;
			setPlaybackRate();
		}

		if (controls.UI_DOWN || controls.UI_UP)
		{
			holdPitchTime += elapsed;
			if (holdPitchTime > 0.5)
			{
				_pitchRepeatTimer += elapsed;
				while (_pitchRepeatTimer >= 0.06)
				{
					_pitchRepeatTimer -= 0.06;
					playbackRate += 0.05 * (controls.UI_UP ? 1 : -1);
					setPlaybackRate();
				}
			}
		}
		else
		{
			holdPitchTime = 0;
			_pitchRepeatTimer = 0;
		}

		if (controls.RESET)
		{
			playbackRate = 1;
			setPlaybackRate();

			curTime = 0;
			FlxG.sound.music.time = 0;
			setVocalsTime(0);
		}

		if (playing)
		{
			var curPos:Float = FlxG.sound.music.time;
			if (FreeplayState.vocals != null)
				FreeplayState.vocals.volume = (FreeplayState.vocals.length > curPos) ? 0.8 : 0;
			if (FreeplayState.opponentVocals != null)
				FreeplayState.opponentVocals.volume = (FreeplayState.opponentVocals.length > curPos) ? 0.8 : 0;

			if (_resyncCooldown > 0)
				_resyncCooldown -= elapsed;
			else
			{
				var synced:Bool = false;
				if (FreeplayState.vocals != null && FreeplayState.vocals.length > curPos && Math.abs(curPos - FreeplayState.vocals.time) >= 35)
				{
					FreeplayState.vocals.time = curPos;
					synced = true;
				}
				if (FreeplayState.opponentVocals != null && FreeplayState.opponentVocals.length > curPos && Math.abs(curPos - FreeplayState.opponentVocals.time) >= 35)
				{
					FreeplayState.opponentVocals.time = curPos;
					synced = true;
				}
				if (synced) _resyncCooldown = 0.5;
			}
		}

		updateTimeTxt();
		updatePlaybackTxt();
		if (_needReposition)
		{
			positionSong();
			_needReposition = false;
		}
	}

	function setVocalsTime(time:Float)
	{
		if (FreeplayState.vocals != null && FreeplayState.vocals.length > time)
			FreeplayState.vocals.time = time;
		if (FreeplayState.opponentVocals != null && FreeplayState.opponentVocals.length > time)
			FreeplayState.opponentVocals.time = time;
	}

	public function pauseOrResume(resume:Bool = false)
	{
		if (FlxG.sound.music == null) return;

		if (resume)
		{
			if (!FlxG.sound.music.playing)
				FlxG.sound.music.resume();

			if (FreeplayState.vocals != null && FreeplayState.vocals.length > FlxG.sound.music.time && !FreeplayState.vocals.playing)
				FreeplayState.vocals.resume();
			if (FreeplayState.opponentVocals != null && FreeplayState.opponentVocals.length > FlxG.sound.music.time && !FreeplayState.opponentVocals.playing)
				FreeplayState.opponentVocals.resume();
		}
		else
		{
			FlxG.sound.music.pause();

			if (FreeplayState.vocals != null)
				FreeplayState.vocals.pause();
			if (FreeplayState.opponentVocals != null)
				FreeplayState.opponentVocals.pause();
		}
	}

	public function switchPlayMusic()
	{
		FlxG.autoPause = (!playingMusic && ClientPrefs.data.autoPause);
		active = visible = playingMusic;

		instance.scoreBG.visible = instance.diffText.visible = instance.scoreText.visible = !playingMusic;
		songTxt.visible = timeTxt.visible = songBG.visible = playbackTxt.visible = playbackBG.visible = progressBar.visible = playingMusic;

		for (sym in playbackSymbols)
			sym.visible = playingMusic;

		holdPitchTime = 0;
		_pitchRepeatTimer = 0;
		_scrubbingMouse = false;
		wasPlaying = false;
		instance.holdTime = 0;
		playbackRate = 1;
		_lastSongLabel = '';
		_lastTimeSec = -1;
		_lastLenSec = -1;
		_lastRateInt = -1;
		_needReposition = true;
		updatePlaybackTxt();

		if (playingMusic && FlxG.sound.music != null)
		{
			instance.bottomText.text = Language.getPhrase('musicplayer_tip', 'SPACE: Pause | Left/Right or Bar: Seek | Up/Down: Pitch | R: Reset | ESC: Exit');
			var songName:String = instance.songs[FreeplayState.curSelected].songName;
			_lastSongLabel = Language.getPhrase('musicplayer_playing', 'PLAYING: {1}', [songName]);
			songTxt.text = _lastSongLabel;

			progressBar.setRange(0, Math.max(1, FlxG.sound.music.length));
			progressBar.setParent(FlxG.sound.music, "time");
			progressBar.numDivisions = 250;
			updateTimeTxt();
			positionSong();
			_needReposition = false;
		}
		else
		{
			progressBar.setRange(0, 1);
			progressBar.setParent(null, "");
			progressBar.numDivisions = 100;

			instance.bottomText.text = instance.bottomString;
			instance.positionHighscore();
		}
		progressBar.updateBar();
	}

	function updatePlaybackTxt()
	{
		var hundredths:Int = Math.round(playbackRate * 100);
		if (hundredths == _lastRateInt) return;
		_lastRateInt = hundredths;

		var whole:Int = Std.int(hundredths / 100);
		var frac:Int = hundredths % 100;
		playbackTxt.text = whole + '.' + (frac < 10 ? '0' : '') + frac + 'x';
		_needReposition = true;
	}

	function positionSong()
	{
		var barW:Float = Math.max(songTxt.width, timeTxt.width);
		songTxt.x = FlxG.width - songTxt.width - 6;

		songBG.scale.x = Math.max(barW + 18, FlxG.width - songTxt.x + 12);
		songBG.x = FlxG.width - (songBG.scale.x * 0.5);

		var songBgLeft:Float = FlxG.width - songBG.scale.x;
		timeTxt.x = Std.int(songBgLeft + (songBG.scale.x - timeTxt.width) * 0.5);

		playbackBG.scale.x = playbackTxt.width + 30;
		playbackBG.x = songBgLeft - (playbackBG.scale.x * 0.5) - 4;

		playbackTxt.x = playbackBG.x - playbackTxt.width * 0.5;
		playbackTxt.y = playbackTxt.height;

		progressBar.setGraphicSize(Std.int(Math.max(100, songBG.scale.x - 24)), 6);
		progressBar.updateHitbox();
		progressBar.x = songBgLeft + 12;
		progressBar.y = songTxt.y + songTxt.height + 10;

		for (i in 0...2)
		{
			var sym = playbackSymbols[i];
			sym.x = playbackTxt.x + (playbackTxt.width - sym.width) * 0.5;
			sym.y = playbackTxt.y + (i == 0 ? -playbackTxt.height : playbackTxt.height);
		}
	}

	function updateTimeTxt()
	{
		if (FlxG.sound.music == null) return;
		var curSec:Int=Math.floor(Math.max(0,FlxG.sound.music.time)/1000);
		var lenSec:Int=Math.floor(Math.max(0,FlxG.sound.music.length)/1000);
		if (curSec == _lastTimeSec && lenSec == _lastLenSec) return;

		_lastTimeSec = curSec;
		_lastLenSec = lenSec;
		var text = FlxStringUtil.formatTime(curSec, false) + ' / ' + FlxStringUtil.formatTime(lenSec, false);
		timeTxt.text = '< ' + text + ' >';
		_needReposition = true;
	}

	function setPlaybackRate()
	{
		#if FLX_PITCH
		if (FlxG.sound.music != null) FlxG.sound.music.pitch = playbackRate;
		if (FreeplayState.vocals != null) FreeplayState.vocals.pitch = playbackRate;
		if (FreeplayState.opponentVocals != null) FreeplayState.opponentVocals.pitch = playbackRate;
		#end
	}

	function get_playing():Bool
	{
		return FlxG.sound.music != null && FlxG.sound.music.playing;
	}

	function set_playbackRate(value:Float):Float
	{
		var rounded:Float = FlxMath.roundDecimal(value, 2);
		if (rounded > 3) rounded = 3;
		else if (rounded < 0.25) rounded = 0.25;
		return playbackRate = rounded;
	}
	override function destroy()
	{
		FlxG.autoPause=ClientPrefs.data.autoPause;
		if(progressBar!=null) progressBar.setParent(null,"");
		instance=null;
		controls=null;
		super.destroy();
	}
}