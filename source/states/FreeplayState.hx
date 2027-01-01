package states;

import backend.WeekData;
import backend.Highscore;
import backend.Song;

import objects.HealthIcon;
import objects.MusicPlayer;

import options.GameplayChangersSubstate;
import substates.ResetScoreSubState;

import flixel.math.FlxMath;
import flixel.util.FlxDestroyUtil;

import openfl.utils.Assets;
import haxe.Json;

class FreeplayState extends MusicBeatState
{
	var songs:Array<SongMetadata> = [];

	private static var curSelected:Int = 0;
	var lerpSelected:Float = 0;
	var curDifficulty:Int = -1;
	private static var lastDifficultyName:String = Difficulty.getDefault();

	var scoreBG:FlxSprite;
	var scoreText:FlxText;
	var diffText:FlxText;
	var lerpScore:Int = 0;
	var lerpRating:Float = 0;
	var intendedScore:Int = 0;
	var intendedRating:Float = 0;
	var _lastLerpScore:Int = -1;
	var _lastLerpRating:Float = -1;
	var _textsSettled:Bool = false;
	var _lastSelected:Int = -1;
	var _vocalFileCache:Map<String, String> = new Map();
	var _mouseHideTimer:Float = 0;

	private var grpSongs:FlxTypedGroup<Alphabet>;
	private var iconArray:Array<HealthIcon> = [];

	var bg:FlxSprite;
	var intendedColor:Int;

	var missingTextBG:FlxSprite;
	var missingText:FlxText;

	var bottomString:String;
	var bottomText:FlxText;
	var bottomBG:FlxSprite;

	var player:MusicPlayer;
	var musicTween:FlxTween;

	override function create()
	{
		Paths.clearStoredMemory();
		Paths.clearUnusedMemory();

		persistentUpdate=true;
		PlayState.isStoryMode=false;

		super.create();
		if(_createStopped) return;

		WeekData.reloadWeekFiles(false);

		#if DISCORD_ALLOWED
		DiscordClient.changePresence("In the Menus", null);
		#end

		if (WeekData.weeksList.length < 1)
		{
			FlxTransitionableState.skipNextTransIn = true;
			persistentUpdate = false;
			MusicBeatState.switchState(new states.ErrorState("NO WEEKS ADDED FOR FREEPLAY\n\nPress ACCEPT to go to the Week Editor Menu.\nPress BACK to return to Main Menu.",
				function() MusicBeatState.switchState(new states.editors.WeekEditorState()),
				function() MusicBeatState.switchState(new states.MainMenuState())));
			return;
		}

		for (i in 0...WeekData.weeksList.length)
		{
			if (weekIsLocked(WeekData.weeksList[i])) continue;

			var leWeek:WeekData = WeekData.weeksLoaded.get(WeekData.weeksList[i]);

			WeekData.setDirectoryFromWeek(leWeek);
			for (song in leWeek.songs)
			{
				var colors:Array<Int> = song[2];
				if (colors == null || colors.length < 3)
					colors = [146, 113, 253];
				addSong(song[0], i, song[1], FlxColor.fromRGB(colors[0], colors[1], colors[2]));
			}
		}
		Mods.loadTopMod();
		callScript('onSongsLoaded',[songs]);

		if(songs.length<1)
		{
			FlxTransitionableState.skipNextTransIn = true;
			persistentUpdate = false;
			MusicBeatState.switchState(new states.ErrorState("NO UNLOCKED SONGS IN FREEPLAY\n\nPress ACCEPT to go to Story Mode.\nPress BACK to return to Main Menu.",
				function() MusicBeatState.switchState(new states.StoryMenuState()),
				function() MusicBeatState.switchState(new states.MainMenuState())));
			return;
		}

		bg = new FlxSprite().loadGraphic(Paths.image('menuDesat'));
		bg.antialiasing = ClientPrefs.data.antialiasing;
		bg.active = false;
		add(bg);
		bg.screenCenter();

		grpSongs = new FlxTypedGroup<Alphabet>();
		add(grpSongs);

		for (i in 0...songs.length)
		{
			var songText:Alphabet = new Alphabet(90, 320, songs[i].songName, true);
			songText.targetY = i;
			songText.alpha = 0.6;
			grpSongs.add(songText);

			songText.scaleX = Math.min(1, 980 / songText.width);
			songText.snapToPosition();
			songText.visible = songText.active = songText.isMenuItem = false;

			iconArray.push(null);
		}
		WeekData.setDirectoryFromWeek();

		scoreText = new FlxText(FlxG.width * 0.7, 5, 0, "", 32);
		scoreText.setFormat(Paths.font("vcr.ttf"), 32, FlxColor.WHITE, RIGHT);
		scoreText.active = false;

		scoreBG = new FlxSprite(scoreText.x - 6, 0).makeGraphic(1, 66, 0xFF000000);
		scoreBG.alpha = 0.6;
		scoreBG.active = false;
		add(scoreBG);

		diffText = new FlxText(scoreText.x, scoreText.y + 36, 0, "", 24);
		diffText.font = scoreText.font;
		diffText.active = false;
		add(diffText);

		add(scoreText);

		missingTextBG = new FlxSprite().makeGraphic(1, 1, FlxColor.BLACK);
		missingTextBG.scale.set(FlxG.width, FlxG.height);
		missingTextBG.updateHitbox();
		missingTextBG.alpha = 0.6;
		missingTextBG.visible = false;
		missingTextBG.active = false;
		add(missingTextBG);

		missingText = new FlxText(50, 0, FlxG.width - 100, '', 24);
		missingText.setFormat(Paths.font("vcr.ttf"), 24, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		missingText.scrollFactor.set();
		missingText.visible = false;
		missingText.active = false;
		add(missingText);

		if (curSelected >= songs.length) curSelected = 0;
		bg.color = songs[curSelected].color;
		intendedColor = bg.color;
		lerpSelected = curSelected;

		curDifficulty = Math.round(Math.max(0, Difficulty.defaultList.indexOf(lastDifficultyName)));

		bottomBG = new FlxSprite(0, FlxG.height - 26).makeGraphic(FlxG.width, 26, 0xFF000000);
		bottomBG.alpha = 0.6;
		bottomBG.active = false;
		add(bottomBG);

		var leText:String = Language.getPhrase("freeplay_tip", "SPACE: Listen | CTRL: Gameplay Changers | TAB: Random | RESET: Reset Score");
		bottomString = leText;
		bottomText = new FlxText(bottomBG.x, bottomBG.y + 4, FlxG.width, leText, 16);
		bottomText.setFormat(Paths.font("vcr.ttf"), 16, FlxColor.WHITE, CENTER);
		bottomText.scrollFactor.set();
		bottomText.active = false;
		add(bottomText);

		player = new MusicPlayer(this);
		add(player);

		changeSelection(0,false);
		updateTexts();
		callStateScriptsPost();
	}

	override function closeSubState()
	{
		if(!_createStopped && player!=null && songs.length>0) changeSelection(0,false);
		persistentUpdate=true;
		super.closeSubState();
	}

	public function addSong(songName:String, weekNum:Int, songCharacter:String, color:Int)
	{
		songs.push(new SongMetadata(songName, weekNum, songCharacter, color));
	}

	function weekIsLocked(name:String):Bool
	{
		var leWeek:WeekData = WeekData.weeksLoaded.get(name);
		return (!leWeek.startUnlocked && leWeek.weekBefore.length > 0 && (!StoryMenuState.weekCompleted.exists(leWeek.weekBefore) || !StoryMenuState.weekCompleted.get(leWeek.weekBefore)));
	}

	var instPlaying:Int = -1;
	public static var vocals:FlxSound = null;
	public static var opponentVocals:FlxSound = null;
	var holdTime:Float = 0;
	var stopMusicPlay:Bool = false;

	function enterSelectedSong(elapsed:Float):Bool
	{
		if(callScript('onSelectSong',[songs[curSelected],curDifficulty])==StateScript.Function_Stop) return false;
		persistentUpdate=false;
		FlxG.mouse.visible = false;
		var songLowercase:String = Paths.formatToSongPath(songs[curSelected].songName);
		var poop:String = Highscore.formatSong(songLowercase, curDifficulty);

		try
		{
			Song.loadFromJson(poop, songLowercase);
			PlayState.isStoryMode = false;
			PlayState.storyDifficulty = curDifficulty;
		}
		catch (e:haxe.Exception)
		{
			persistentUpdate = true;
			var errorStr:String = e.message;
			if (errorStr.contains('There is no TEXT asset with an ID of'))
				errorStr = 'Missing file: ' + errorStr.substring(errorStr.indexOf(songLowercase), errorStr.length - 1);
			else
				errorStr += '\n\n' + e.stack;

			missingText.text = 'ERROR WHILE LOADING CHART:\n$errorStr';
			missingText.screenCenter(Y);
			missingText.visible = true;
			missingTextBG.visible = true;
			FlxG.sound.play(Paths.sound('cancelMenu'));

			updateTexts(elapsed);
			return false;
		}

		@:privateAccess
		if (PlayState._lastLoadedModDirectory != Mods.currentModDirectory)
			Paths.freeGraphicsFromMemory();

		LoadingState.prepareToSong();
		LoadingState.loadAndSwitchState(new PlayState());
		#if !SHOW_LOADING_SCREEN
		if (FlxG.sound.music != null) FlxG.sound.music.stop();
		#end
		stopMusicPlay = true;

		destroyFreeplayVocals();
		#if (MODS_ALLOWED && DISCORD_ALLOWED)
		DiscordClient.loadModRPC();
		#end
		return true;
	}

	override function update(elapsed:Float)
	{
		if(preUpdate(elapsed)) return;
		if(_createStopped || songs.length<1)
		{
			super.update(elapsed);
			return;
		}

		if (FlxG.sound.music != null && FlxG.sound.music.volume < 0.7)
			FlxG.sound.music.volume = Math.min(0.7, FlxG.sound.music.volume + 0.5 * elapsed);

		lerpScore = Math.floor(FlxMath.lerp(intendedScore, lerpScore, Math.exp(-elapsed * 24)));
		lerpRating = FlxMath.lerp(intendedRating, lerpRating, Math.exp(-elapsed * 12));

		if (Math.abs(lerpScore - intendedScore) <= 10)
			lerpScore = intendedScore;
		if (Math.abs(lerpRating - intendedRating) <= 0.01)
			lerpRating = intendedRating;

		var shiftMult:Int = FlxG.keys.pressed.SHIFT ? 3 : 1;

		if (!player.playingMusic)
		{
			if (lerpScore != _lastLerpScore || lerpRating != _lastLerpRating)
			{
				_lastLerpScore = lerpScore;
				_lastLerpRating = lerpRating;

				var ratingSplit:Array<String> = Std.string(CoolUtil.floorDecimal(lerpRating * 100, 2)).split('.');
				if (ratingSplit.length < 2)
					ratingSplit.push('');
				while (ratingSplit[1].length < 2)
					ratingSplit[1] += '0';

				scoreText.text = Language.getPhrase('personal_best', 'PERSONAL BEST: {1} ({2}%)', [lerpScore, ratingSplit.join('.')]);
				positionHighscore();
			}

			if (FlxG.mouse.deltaScreenX != 0 || FlxG.mouse.deltaScreenY != 0)
			{
				FlxG.mouse.visible = true;
				_mouseHideTimer = 0;
			}
			else if (FlxG.mouse.visible)
			{
				_mouseHideTimer += elapsed;
				if (_mouseHideTimer > 2) FlxG.mouse.visible = false;
			}

			if (songs.length > 1)
			{
				if (FlxG.keys.justPressed.HOME)
				{
					changeSelection(-curSelected);
					holdTime = 0;
				}
				else if (FlxG.keys.justPressed.END)
				{
					changeSelection((songs.length - 1) - curSelected);
					holdTime = 0;
				}
				else if (FlxG.keys.justPressed.TAB)
				{
					var next:Int = FlxG.random.int(0, songs.length - 1, [curSelected]);
					changeSelection(next - curSelected);
					holdTime = 0;
				}

				if (controls.UI_UP_P)
				{
					changeSelection(-shiftMult);
					holdTime = 0;
				}
				if (controls.UI_DOWN_P)
				{
					changeSelection(shiftMult);
					holdTime = 0;
				}

				if (controls.UI_DOWN || controls.UI_UP)
				{
					var checkLastHold:Int = Math.floor((holdTime - 0.5) * 10);
					holdTime += elapsed;
					var checkNewHold:Int = Math.floor((holdTime - 0.5) * 10);

					if (holdTime > 0.5 && checkNewHold - checkLastHold > 0)
						changeSelection((checkNewHold - checkLastHold) * (controls.UI_UP ? -shiftMult : shiftMult));
				}

				if (FlxG.mouse.wheel != 0)
				{
					FlxG.sound.play(Paths.sound('scrollMenu'), 0.2);
					changeSelection(-shiftMult * FlxG.mouse.wheel, false);
				}
			}

			if (controls.UI_LEFT_P)
			{
				changeDiff(-1);
				_updateSongLastDifficulty();
			}
			else if (controls.UI_RIGHT_P)
			{
				changeDiff(1);
				_updateSongLastDifficulty();
			}

			if (FlxG.mouse.justPressed || FlxG.mouse.justPressedRight)
			{
				var mx:Float = FlxG.mouse.screenX;
				var my:Float = FlxG.mouse.screenY;
				if (mx >= scoreText.x - 6 && my <= 66)
				{
					changeDiff(FlxG.mouse.justPressedRight ? -1 : 1);
					_updateSongLastDifficulty();
				}
				else if (FlxG.mouse.justPressed && my < FlxG.height - 26)
				{
					for (i in _lastVisibles)
					{
						var item:Alphabet = grpSongs.members[i];
						if (item != null && mx >= item.x && mx <= item.x + item.width + 150 && my >= item.y && my <= item.y + Math.max(item.height, 70))
						{
							if (i == curSelected)
							{
								enterSelectedSong(elapsed);
								super.update(elapsed);
								return;
							}
							else
							{
								changeSelection(i - curSelected);
							}
							break;
						}
					}
				}
			}
		}

		if (controls.BACK)
		{
			if (player.playingMusic)
			{
				if (FlxG.sound.music != null) FlxG.sound.music.stop();
				destroyFreeplayVocals();
				if (FlxG.sound.music != null) FlxG.sound.music.volume = 0;
				instPlaying = -1;
				_lastLerpScore = -1;

				player.playingMusic = false;
				player.switchPlayMusic();

				FlxG.sound.playMusic(Paths.music('freakyMenu'),0);
				if(musicTween!=null) musicTween.cancel();
				musicTween=FlxTween.tween(FlxG.sound.music,{volume:1},1,{onComplete:(_)->musicTween=null});
			}
			else if(callScript('onBack')!=StateScript.Function_Stop)
			{
				persistentUpdate=false;
				FlxG.mouse.visible=false;
				FlxG.sound.play(Paths.sound('cancelMenu'));
				MusicBeatState.switchState(new MainMenuState());
			}
		}

		if (FlxG.keys.justPressed.CONTROL && !player.playingMusic)
		{
			persistentUpdate = false;
			openSubState(new GameplayChangersSubstate());
		}
		else if (FlxG.keys.justPressed.SPACE)
		{
			if (instPlaying != curSelected && !player.playingMusic)
			{
				if(musicTween!=null)
				{
					musicTween.cancel();
					musicTween=null;
				}
				destroyFreeplayVocals();
				if(FlxG.sound.music!=null) FlxG.sound.music.volume=0;

				Mods.currentModDirectory = songs[curSelected].folder;
				var songLowercase:String = Paths.formatToSongPath(songs[curSelected].songName);
				var poop:String = Highscore.formatSong(songLowercase, curDifficulty);
				try
				{
					Song.loadFromJson(poop, songLowercase);
				}
				catch (e:haxe.Exception)
				{
					if (FlxG.sound.music != null) FlxG.sound.music.volume = 0.7;
					missingText.text = 'ERROR WHILE LOADING CHART:\n${e.message}';
					missingText.screenCenter(Y);
					missingText.visible = true;
					missingTextBG.visible = true;
					FlxG.sound.play(Paths.sound('cancelMenu'));
					updateTexts(elapsed);
					super.update(elapsed);
					return;
				}

				if (PlayState.SONG.needsVoices)
				{
					vocals = new FlxSound();
					try
					{
						var playerVocals:String = getVocalFromCharacter(PlayState.SONG.player1);
						var loadedVocals = Paths.voices(PlayState.SONG.song, (playerVocals != null && playerVocals.length > 0) ? playerVocals : 'Player');
						if (loadedVocals == null) loadedVocals = Paths.voices(PlayState.SONG.song);

						if (loadedVocals != null && loadedVocals.length > 0)
						{
							vocals.loadEmbedded(loadedVocals);
							FlxG.sound.list.add(vocals);
							vocals.persist = vocals.looped = true;
							vocals.volume = 0.8;
							vocals.play();
							vocals.pause();
						}
						else vocals = FlxDestroyUtil.destroy(vocals);
					}
					catch (e:Dynamic)
					{
						vocals = FlxDestroyUtil.destroy(vocals);
					}

					opponentVocals = new FlxSound();
					try
					{
						var oppVocals:String = getVocalFromCharacter(PlayState.SONG.player2);
						var loadedVocals = Paths.voices(PlayState.SONG.song, (oppVocals != null && oppVocals.length > 0) ? oppVocals : 'Opponent');

						if (loadedVocals != null && loadedVocals.length > 0)
						{
							opponentVocals.loadEmbedded(loadedVocals);
							FlxG.sound.list.add(opponentVocals);
							opponentVocals.persist = opponentVocals.looped = true;
							opponentVocals.volume = 0.8;
							opponentVocals.play();
							opponentVocals.pause();
						}
						else opponentVocals = FlxDestroyUtil.destroy(opponentVocals);
					}
					catch (e:Dynamic)
					{
						opponentVocals = FlxDestroyUtil.destroy(opponentVocals);
					}
				}

				FlxG.sound.playMusic(Paths.inst(PlayState.SONG.song), 0.8);
				FlxG.sound.music.pause();
				instPlaying = curSelected;

				player.playingMusic = true;
				player.curTime = 0;
				player.switchPlayMusic();
				player.pauseOrResume(true);
			}
			else if (instPlaying == curSelected && player.playingMusic)
			{
				player.pauseOrResume(!player.playing);
			}
		}
		else if (controls.ACCEPT && !player.playingMusic)
		{
			enterSelectedSong(elapsed);
			super.update(elapsed);
			return;
		}
		else if (controls.RESET && !player.playingMusic)
		{
			persistentUpdate = false;
			openSubState(new ResetScoreSubState(songs[curSelected].songName, curDifficulty, songs[curSelected].songCharacter));
			FlxG.sound.play(Paths.sound('scrollMenu'));
		}

		updateTexts(elapsed);
		super.update(elapsed);
	}

	function getVocalFromCharacter(char:String):String
	{
		if (char == null || char.length == 0) return null;
		var key:String = '${Mods.currentModDirectory}:$char';
		if (_vocalFileCache.exists(key))
			return _vocalFileCache.get(key);

		var result:String = null;
		try
		{
			var path:String = Paths.getPath('characters/$char.json', TEXT);
			#if MODS_ALLOWED
			var character:Dynamic = Json.parse(File.getContent(path));
			#else
			var character:Dynamic = Json.parse(Assets.getText(path));
			#end
			result = character.vocals_file;
		}
		catch (e:Dynamic) {}
		_vocalFileCache.set(key, result);
		return result;
	}

	public static function destroyFreeplayVocals()
	{
		if (vocals != null)
		{
			vocals.stop();
			FlxG.sound.list.remove(vocals, true);
		}
		vocals = FlxDestroyUtil.destroy(vocals);

		if (opponentVocals != null)
		{
			opponentVocals.stop();
			FlxG.sound.list.remove(opponentVocals, true);
		}
		opponentVocals = FlxDestroyUtil.destroy(opponentVocals);
	}

	function changeDiff(change:Int = 0)
	{
		if (player.playingMusic)
			return;

		curDifficulty = FlxMath.wrap(curDifficulty + change, 0, Difficulty.list.length - 1);
		#if !switch
		intendedScore = Highscore.getScore(songs[curSelected].songName, curDifficulty);
		intendedRating = Highscore.getRating(songs[curSelected].songName, curDifficulty);
		#end

		lastDifficultyName = Difficulty.getString(curDifficulty, false);
		var displayDiff:String = Difficulty.getString(curDifficulty);
		diffText.text = (Difficulty.list.length > 1) ? ('< ' + displayDiff.toUpperCase() + ' >') : displayDiff.toUpperCase();

		positionHighscore();
		missingText.visible=false;
		missingTextBG.visible=false;
		callScript('onChangeDiff',[curDifficulty,displayDiff]);
	}

	function changeSelection(change:Int = 0, playSound:Bool = true)
	{
		if (player.playingMusic)
			return;

		curSelected = FlxMath.wrap(curSelected + change, 0, songs.length - 1);
		_textsSettled = false;
		if (playSound) FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);

		var newColor:Int = songs[curSelected].color;
		if (newColor != intendedColor)
		{
			intendedColor = newColor;
			FlxTween.cancelTweensOf(bg);
			FlxTween.color(bg, 1, bg.color, intendedColor);
		}

		if (_lastSelected >= 0 && _lastSelected < grpSongs.members.length)
		{
			grpSongs.members[_lastSelected].alpha = 0.6;
			if (iconArray[_lastSelected] != null) iconArray[_lastSelected].alpha = 0.6;
		}
		grpSongs.members[curSelected].alpha = 1;
		if (iconArray[curSelected] != null) iconArray[curSelected].alpha = 1;
		_lastSelected = curSelected;

		Mods.currentModDirectory = songs[curSelected].folder;
		PlayState.storyWeek = songs[curSelected].week;
		Difficulty.loadFromWeek();

		var savedDiff:String = songs[curSelected].lastDifficulty;
		var lastDiff:Int = Difficulty.list.indexOf(lastDifficultyName);
		if (savedDiff != null && Difficulty.list.contains(savedDiff))
			curDifficulty = Math.round(Math.max(0, Difficulty.list.indexOf(savedDiff)));
		else if (lastDiff > -1)
			curDifficulty = lastDiff;
		else if (Difficulty.list.contains(Difficulty.getDefault()))
			curDifficulty = Math.round(Math.max(0, Difficulty.list.indexOf(Difficulty.getDefault())));
		else
			curDifficulty = 0;

		changeDiff();
		_updateSongLastDifficulty();
		callScript('onChangeSelection',[curSelected,songs[curSelected]]);
	}

	inline private function _updateSongLastDifficulty()
		songs[curSelected].lastDifficulty = Difficulty.getString(curDifficulty, false);

	private function positionHighscore()
	{
		scoreText.x = FlxG.width - scoreText.width - 6;
		scoreBG.scale.x = FlxG.width - scoreText.x + 6;
		scoreBG.x = FlxG.width - (scoreBG.scale.x / 2);
		diffText.x = Std.int(scoreBG.x + (scoreBG.width / 2));
		diffText.x -= diffText.width / 2;
	}

	var _drawDistance:Int = 4;
	var _lastVisibles:Array<Int> = [];
	public function updateTexts(elapsed:Float = 0.0)
	{
		if (elapsed > 0 && _textsSettled)
			return;

		lerpSelected = FlxMath.lerp(curSelected, lerpSelected, Math.exp(-elapsed * 9.6));
		if (elapsed > 0 && Math.abs(lerpSelected - curSelected) < 0.001)
		{
			lerpSelected = curSelected;
			_textsSettled = true;
		}

		for (i in _lastVisibles)
		{
			grpSongs.members[i].visible = grpSongs.members[i].active = false;
			if (iconArray[i] != null) iconArray[i].visible = iconArray[i].active = false;
		}
		_lastVisibles.resize(0);

		var min:Int = Std.int(Math.max(0, Math.floor(lerpSelected - _drawDistance)));
		var max:Int = Std.int(Math.min(songs.length, Math.ceil(lerpSelected + _drawDistance)));
		var insertPos:Int = members.indexOf(grpSongs) + 1;
		for (i in min...max)
		{
			var item:Alphabet = grpSongs.members[i];
			item.visible = item.active = true;
			item.x = ((item.targetY - lerpSelected) * item.distancePerItem.x) + item.startPosition.x;
			item.y = ((item.targetY - lerpSelected) * 1.3 * item.distancePerItem.y) + item.startPosition.y;

			var icon:HealthIcon = iconArray[i];
			if (icon == null)
			{
				var prevMod:String = Mods.currentModDirectory;
				Mods.currentModDirectory = songs[i].folder;
				icon = new HealthIcon(songs[i].songCharacter);
				Mods.currentModDirectory = prevMod;
				icon.sprTracker = item;
				icon.setPosition(item.x + item.width + 10, item.y - 30);
				iconArray[i] = icon;
				insert(insertPos, icon);
			}
			icon.alpha = (i == curSelected) ? 1 : 0.6;
			icon.visible = icon.active = true;
			_lastVisibles.push(i);
		}
	}

	override function destroy():Void
	{
		if(musicTween!=null)
		{
			musicTween.cancel();
			musicTween=null;
		}
		FlxTween.cancelTweensOf(bg);
		destroyFreeplayVocals();
		super.destroy();

		FlxG.autoPause = ClientPrefs.data.autoPause;
		if (FlxG.sound.music != null && !FlxG.sound.music.playing && !stopMusicPlay)
			FlxG.sound.playMusic(Paths.music('freakyMenu'));
	}
}

class SongMetadata
{
	public var songName:String = "";
	public var week:Int = 0;
	public var songCharacter:String = "";
	public var color:Int = -7179779;
	public var folder:String = "";
	public var lastDifficulty:String = null;

	public function new(song:String, week:Int, songCharacter:String, color:Int)
	{
		this.songName = song;
		this.week = week;
		this.songCharacter = songCharacter;
		this.color = color;
		this.folder = Mods.currentModDirectory;
		if (this.folder == null) this.folder = '';
	}
}