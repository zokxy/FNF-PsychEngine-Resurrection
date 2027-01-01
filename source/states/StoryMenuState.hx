package states;

import backend.WeekData;
import backend.Highscore;
import backend.Song;

import flixel.group.FlxGroup;
import flixel.graphics.FlxGraphic;

import objects.MenuItem;
import objects.MenuCharacter;

import options.GameplayChangersSubstate;
import substates.ResetScoreSubState;

import backend.StageData;

class StoryMenuState extends MusicBeatState
{
	public static var weekCompleted:Map<String, Bool> = new Map<String, Bool>();

	var scoreText:FlxText;

	private static var lastDifficultyName:String = '';
	var curDifficulty:Int = 1;

	var txtWeekTitle:FlxText;
	var bgSprite:FlxSprite;
	var bgYellow:FlxSprite;
	var blackBarThingie:FlxSprite;
	var tracksSprite:FlxSprite;

	private static var curWeek:Int = 0;

	var txtTracklist:FlxText;

	var grpWeekText:FlxTypedGroup<MenuItem>;
	var grpWeekCharacters:FlxTypedGroup<MenuCharacter>;
	var grpLocks:FlxTypedGroup<FlxSprite>;

	var difficultySelectors:FlxGroup;
	var sprDifficulty:FlxSprite;
	var leftArrow:FlxSprite;
	var rightArrow:FlxSprite;

	var loadedWeeks:Array<WeekData> = [];
	var _lastBgAsset:String = null;
	var _weeksSettled:Bool = false;
	var _mouseHideTimer:Float = 0;

	override function create()
	{
		Paths.clearStoredMemory();
		Paths.clearUnusedMemory();

		persistentUpdate=persistentDraw=true;
		PlayState.isStoryMode=true;

		super.create();
		if(_createStopped) return;

		WeekData.reloadWeekFiles(true);

		#if DISCORD_ALLOWED
		DiscordClient.changePresence("In the Menus", null);
		#end

		if (WeekData.weeksList.length < 1)
		{
			FlxTransitionableState.skipNextTransIn = true;
			persistentUpdate = false;
			MusicBeatState.switchState(new states.ErrorState("NO WEEKS ADDED FOR STORY MODE\n\nPress ACCEPT to go to the Week Editor Menu.\nPress BACK to return to Main Menu.",
				function() MusicBeatState.switchState(new states.editors.WeekEditorState()),
				function() MusicBeatState.switchState(new states.MainMenuState())));
			return;
		}

		scoreText = new FlxText(10, 10, 0, Language.getPhrase('week_score', 'WEEK SCORE: {1}', [0]), 36);
		scoreText.setFormat(Paths.font("vcr.ttf"), 32);
		scoreText.active = false;

		txtWeekTitle = new FlxText(FlxG.width * 0.7, 10, 0, "", 32);
		txtWeekTitle.setFormat(Paths.font("vcr.ttf"), 32, FlxColor.WHITE, RIGHT);
		txtWeekTitle.alpha = 0.7;
		txtWeekTitle.active = false;

		var ui_tex = Paths.getSparrowAtlas('campaign_menu_UI_assets');
		bgYellow=new FlxSprite(0,56).makeGraphic(1,1,0xFFF9CF51);
		bgYellow.scale.set(FlxG.width, 386);
		bgYellow.updateHitbox();
		bgYellow.active = false;

		bgSprite = new FlxSprite(0, 56);
		bgSprite.active = false;

		grpWeekText = new FlxTypedGroup<MenuItem>();
		add(grpWeekText);

		blackBarThingie=new FlxSprite().makeGraphic(1,1,FlxColor.BLACK);
		blackBarThingie.scale.set(FlxG.width, 56);
		blackBarThingie.updateHitbox();
		blackBarThingie.active = false;
		add(blackBarThingie);

		grpWeekCharacters = new FlxTypedGroup<MenuCharacter>();

		grpLocks = new FlxTypedGroup<FlxSprite>();
		add(grpLocks);

		var num:Int = 0;
		var itemTargetY:Float = 0;
		for (i in 0...WeekData.weeksList.length)
		{
			var weekFile:WeekData = WeekData.weeksLoaded.get(WeekData.weeksList[i]);
			var isLocked:Bool = weekIsLocked(WeekData.weeksList[i]);
			if (!isLocked || !weekFile.hiddenUntilUnlocked)
			{
				loadedWeeks.push(weekFile);
				WeekData.setDirectoryFromWeek(weekFile);
				var weekThing:MenuItem = new MenuItem(0, bgSprite.y + 396, WeekData.weeksList[i]);
				weekThing.y += ((weekThing.height + 20) * num);
				weekThing.ID = num;
				weekThing.targetY = itemTargetY;
				itemTargetY += Math.max(weekThing.height, 110) + 10;
				grpWeekText.add(weekThing);
				weekThing.screenCenter(X);

				if (isLocked)
				{
					var lock:FlxSprite = new FlxSprite(weekThing.width + 10 + weekThing.x);
					lock.antialiasing = ClientPrefs.data.antialiasing;
					lock.frames = ui_tex;
					lock.animation.addByPrefix('lock', 'lock');
					lock.animation.play('lock');
					lock.ID = num;
					grpLocks.add(lock);
				}
				num++;
			}
		}

		callScript('onWeeksLoaded',[loadedWeeks]);

		if(loadedWeeks.length<1)
		{
			FlxTransitionableState.skipNextTransIn = true;
			persistentUpdate = false;
			MusicBeatState.switchState(new states.ErrorState("NO VISIBLE WEEKS FOR STORY MODE\n\nPress BACK to return to Main Menu.",
				null,
				function() MusicBeatState.switchState(new states.MainMenuState())));
			return;
		}

		if (curWeek >= loadedWeeks.length) curWeek = 0;

		WeekData.setDirectoryFromWeek(loadedWeeks[curWeek]);
		var charArray:Array<String> = loadedWeeks[curWeek].weekCharacters;
		for (char in 0...3)
		{
			var weekCharacterThing:MenuCharacter = new MenuCharacter((FlxG.width * 0.25) * (1 + char) - 150, charArray[char]);
			weekCharacterThing.y += 70;
			grpWeekCharacters.add(weekCharacterThing);
		}

		difficultySelectors = new FlxGroup();
		add(difficultySelectors);

		leftArrow = new FlxSprite(850, grpWeekText.members[0].y + 10);
		leftArrow.antialiasing = ClientPrefs.data.antialiasing;
		leftArrow.frames = ui_tex;
		leftArrow.animation.addByPrefix('idle', "arrow left");
		leftArrow.animation.addByPrefix('press', "arrow push left");
		leftArrow.animation.play('idle');
		difficultySelectors.add(leftArrow);

		Difficulty.resetList();
		if (lastDifficultyName == '')
			lastDifficultyName = Difficulty.getDefault();
		curDifficulty = Math.round(Math.max(0, Difficulty.defaultList.indexOf(lastDifficultyName)));

		sprDifficulty = new FlxSprite(0, leftArrow.y);
		sprDifficulty.antialiasing = ClientPrefs.data.antialiasing;
		difficultySelectors.add(sprDifficulty);

		rightArrow = new FlxSprite(leftArrow.x + 376, leftArrow.y);
		rightArrow.antialiasing = ClientPrefs.data.antialiasing;
		rightArrow.frames = ui_tex;
		rightArrow.animation.addByPrefix('idle', 'arrow right');
		rightArrow.animation.addByPrefix('press', "arrow push right", 24, false);
		rightArrow.animation.play('idle');
		difficultySelectors.add(rightArrow);

		add(bgYellow);
		add(bgSprite);
		add(grpWeekCharacters);

		tracksSprite=new FlxSprite(FlxG.width*0.07+100,bgSprite.y+425).loadGraphic(Paths.image('Menu_Tracks'));
		tracksSprite.antialiasing = ClientPrefs.data.antialiasing;
		tracksSprite.x -= tracksSprite.width / 2;
		tracksSprite.active = false;
		add(tracksSprite);

		txtTracklist = new FlxText(FlxG.width * 0.05, tracksSprite.y + 60, 0, "", 32);
		txtTracklist.alignment = CENTER;
		txtTracklist.font = Paths.font("vcr.ttf");
		txtTracklist.color = 0xFFe55777;
		txtTracklist.active = false;
		add(txtTracklist);
		add(scoreText);
		add(txtWeekTitle);

		changeWeek();
		changeDifficulty();

		callStateScriptsPost();
	}

	override function closeSubState()
	{
		persistentUpdate=true;
		if(!_createStopped && loadedWeeks.length>0) changeWeek();
		super.closeSubState();
	}

	inline function isOver(spr:FlxSprite, mx:Float, my:Float):Bool
		return spr != null && spr.visible && mx >= spr.x && mx <= spr.x + spr.width && my >= spr.y && my <= spr.y + spr.height;

	override function update(elapsed:Float)
	{
		if(preUpdate(elapsed)) return;
		if(_createStopped){super.update(elapsed); return;}
		if(loadedWeeks.length<1)
		{
			if (controls.BACK && !movedBack && !selectedWeek)
			{
				FlxG.sound.play(Paths.sound('cancelMenu'));
				movedBack = true;
				MusicBeatState.switchState(new MainMenuState());
			}
			super.update(elapsed);
			return;
		}

		if (intendedScore != lerpScore)
		{
			lerpScore = Math.floor(FlxMath.lerp(intendedScore, lerpScore, Math.exp(-elapsed * 30)));
			if (Math.abs(intendedScore - lerpScore) < 10) lerpScore = intendedScore;

			scoreText.text = Language.getPhrase('week_score', 'WEEK SCORE: {1}', [lerpScore]);
		}

		if (!movedBack && !selectedWeek)
		{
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

			var changeDiff:Bool = false;
			if (controls.UI_UP_P)
			{
				changeWeek(-1);
				FlxG.sound.play(Paths.sound('scrollMenu'));
				changeDiff = true;
			}

			if (controls.UI_DOWN_P)
			{
				changeWeek(1);
				FlxG.sound.play(Paths.sound('scrollMenu'));
				changeDiff = true;
			}

			if (FlxG.mouse.wheel != 0)
			{
				FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
				changeWeek(-FlxG.mouse.wheel);
				changeDifficulty();
			}

			var wantRight:String = controls.UI_RIGHT ? 'press' : 'idle';
			if (rightArrow.animation.curAnim == null || rightArrow.animation.curAnim.name != wantRight)
				rightArrow.animation.play(wantRight);

			var wantLeft:String = controls.UI_LEFT ? 'press' : 'idle';
			if (leftArrow.animation.curAnim == null || leftArrow.animation.curAnim.name != wantLeft)
				leftArrow.animation.play(wantLeft);

			if (controls.UI_RIGHT_P)
				changeDifficulty(1);
			else if (controls.UI_LEFT_P)
				changeDifficulty(-1);
			else if (changeDiff)
				changeDifficulty();

			if (FlxG.mouse.justPressed)
			{
				var mx:Float = FlxG.mouse.screenX;
				var my:Float = FlxG.mouse.screenY;
				if (difficultySelectors.visible && isOver(leftArrow, mx, my))
				{
					leftArrow.animation.play('press', true);
					changeDifficulty(-1);
				}
				else if (difficultySelectors.visible && isOver(rightArrow, mx, my))
				{
					rightArrow.animation.play('press', true);
					changeDifficulty(1);
				}
				else if (my > 442)
				{
					for (num => item in grpWeekText.members)
					{
						if (isOver(item, mx, my))
						{
							if (num == curWeek)
								selectWeek();
							else
							{
								changeWeek(num - curWeek);
								FlxG.sound.play(Paths.sound('scrollMenu'));
								changeDifficulty();
							}
							break;
						}
					}
				}
			}

			if (FlxG.keys.justPressed.CONTROL)
			{
				persistentUpdate = false;
				openSubState(new GameplayChangersSubstate());
			}
			else if (controls.RESET)
			{
				persistentUpdate = false;
				openSubState(new ResetScoreSubState('', curDifficulty, '', curWeek));
			}
			else if (controls.ACCEPT)
				selectWeek();
		}

		if(controls.BACK && !movedBack && !selectedWeek && callScript('onBack')!=StateScript.Function_Stop)
		{
			FlxG.mouse.visible=false;
			FlxG.sound.play(Paths.sound('cancelMenu'));
			movedBack=true;
			MusicBeatState.switchState(new MainMenuState());
		}

		super.update(elapsed);

		if (!_weeksSettled)
		{
			var offY:Float = grpWeekText.members[curWeek].targetY;
			var lerpFactor:Float = Math.exp(-elapsed * 10.2);
			var settled:Bool = true;
			for (item in grpWeekText.members)
			{
				var destY:Float = item.targetY - offY + 480;
				item.y = FlxMath.lerp(destY, item.y, lerpFactor);
				if (Math.abs(destY - item.y) > 0.25)
					settled = false;
				else
					item.y = destY;
				item.visible = (item.y + item.height > 420 && item.y < FlxG.height + 60);
			}
			for (lock in grpLocks.members)
			{
				var targetWeek = grpWeekText.members[lock.ID];
				if (targetWeek != null)
				{
					lock.visible = targetWeek.visible;
					lock.y = targetWeek.y + targetWeek.height * 0.5 - lock.height * 0.5;
				}
			}
			_weeksSettled = settled;
		}
	}

	var movedBack:Bool = false;
	var selectedWeek:Bool = false;
	var stopspamming:Bool = false;

	function selectWeek()
	{
		if(callScript('onSelectWeek',[loadedWeeks[curWeek],curDifficulty])==StateScript.Function_Stop) return;
		if(!weekIsLocked(loadedWeeks[curWeek].fileName))
		{
			var songArray:Array<String> = [];
			var leWeek:Array<Dynamic> = loadedWeeks[curWeek].songs;
			if(leWeek==null || leWeek.length==0) return;
			for (i in 0...leWeek.length)
				songArray.push(leWeek[i][0]);

			try
			{
				PlayState.storyPlaylist = songArray;
				PlayState.isStoryMode = true;
				selectedWeek = true;
				FlxG.mouse.visible = false;

				var diffic:String = Difficulty.getFilePath(curDifficulty);
				if (diffic == null) diffic = '';

				PlayState.storyDifficulty = curDifficulty;

				var firstSong:String = Paths.formatToSongPath(PlayState.storyPlaylist[0]);
				Song.loadFromJson(firstSong + diffic, firstSong);
				PlayState.campaignScore = 0;
				PlayState.campaignMisses = 0;
			}
			catch (e:Dynamic)
			{
				selectedWeek = false;
				trace('ERROR! $e');
				return;
			}

			if (!stopspamming)
			{
				FlxG.sound.play(Paths.sound('confirmMenu'));

				grpWeekText.members[curWeek].isFlashing = true;
				for (char in grpWeekCharacters.members)
				{
					if (char.character != '' && char.hasConfirmAnimation)
						char.animation.play('confirm');
				}
				stopspamming = true;
			}

			var directory = StageData.forceNextDirectory;
			LoadingState.loadNextDirectory();
			StageData.forceNextDirectory = directory;

			@:privateAccess
			if (PlayState._lastLoadedModDirectory != Mods.currentModDirectory)
				Paths.freeGraphicsFromMemory();

			LoadingState.prepareToSong();
			new FlxTimer().start(1, function(_)
			{
				#if !SHOW_LOADING_SCREEN
				if (FlxG.sound.music != null) FlxG.sound.music.stop();
				#end
				LoadingState.loadAndSwitchState(new PlayState(), true);
				FreeplayState.destroyFreeplayVocals();
			});

			#if (MODS_ALLOWED && DISCORD_ALLOWED)
			DiscordClient.loadModRPC();
			#end
		}
		else FlxG.sound.play(Paths.sound('cancelMenu'));
	}

	function changeDifficulty(change:Int = 0):Void
	{
		curDifficulty = FlxMath.wrap(curDifficulty + change, 0, Difficulty.list.length - 1);

		WeekData.setDirectoryFromWeek(loadedWeeks[curWeek]);

		var diff:String = Difficulty.getString(curDifficulty, false);
		var newImage:FlxGraphic = Paths.image('menudifficulties/' + Paths.formatToSongPath(diff));

		if (sprDifficulty.graphic != newImage)
		{
			sprDifficulty.loadGraphic(newImage);
			sprDifficulty.x = leftArrow.x + 60 + (308 - sprDifficulty.width) / 3;
			sprDifficulty.alpha = 0;
			sprDifficulty.y = leftArrow.y - sprDifficulty.height + 50;

			FlxTween.cancelTweensOf(sprDifficulty);
			FlxTween.tween(sprDifficulty, {y: sprDifficulty.y + 30, alpha: 1}, 0.07);
		}
		lastDifficultyName = diff;

		#if !switch
		intendedScore=Highscore.getWeekScore(loadedWeeks[curWeek].fileName,curDifficulty);
		#end
		callScript('onChangeDifficulty',[curDifficulty,diff]);
	}

	var lerpScore:Int = 0;
	var intendedScore:Int = 0;

	function changeWeek(change:Int = 0):Void
	{
		curWeek = FlxMath.wrap(curWeek + change, 0, loadedWeeks.length - 1);
		_weeksSettled = false;

		var leWeek:WeekData = loadedWeeks[curWeek];
		WeekData.setDirectoryFromWeek(leWeek);

		var leName:String = Language.getPhrase('storyname_${leWeek.fileName}', leWeek.storyName);
		txtWeekTitle.text = leName.toUpperCase();
		txtWeekTitle.x = FlxG.width - (txtWeekTitle.width + 10);

		var unlocked:Bool = !weekIsLocked(leWeek.fileName);
		for (num => item in grpWeekText.members)
			item.alpha = (num == curWeek && unlocked) ? 1 : 0.6;

		var assetName:String = leWeek.weekBackground;
		if (assetName == null || assetName.length < 1)
		{
			bgSprite.visible = false;
			_lastBgAsset = null;
		}
		else
		{
			bgSprite.visible = true;
			var bgKey:String = '${Mods.currentModDirectory}:$assetName';
			if (_lastBgAsset != bgKey)
			{
				_lastBgAsset = bgKey;
				bgSprite.loadGraphic(Paths.image('menubackgrounds/menu_' + assetName));
			}
		}
		PlayState.storyWeek = curWeek;

		Difficulty.loadFromWeek();
		difficultySelectors.visible = unlocked;

		if(Difficulty.list.contains(Difficulty.getDefault()))
			curDifficulty=Math.round(Math.max(0,Difficulty.list.indexOf(Difficulty.getDefault())));
		else
			curDifficulty = 0;

		var newPos:Int = Difficulty.list.indexOf(lastDifficultyName);
		if (newPos > -1)
			curDifficulty = newPos;

		updateText();
		callScript('onChangeWeek',[curWeek,loadedWeeks[curWeek]]);
	}

	function weekIsLocked(name:String):Bool
	{
		var leWeek:WeekData = WeekData.weeksLoaded.get(name);
		return (!leWeek.startUnlocked && leWeek.weekBefore.length > 0 && (!weekCompleted.exists(leWeek.weekBefore) || !weekCompleted.get(leWeek.weekBefore)));
	}

	function updateText()
	{
		var leWeek:WeekData = loadedWeeks[curWeek];
		var weekArray:Array<String> = leWeek.weekCharacters;
		for (i in 0...grpWeekCharacters.length)
			grpWeekCharacters.members[i].changeCharacter(weekArray[i]);

		var out:String = '';
		for (i in 0...leWeek.songs.length)
			out += leWeek.songs[i][0] + '\n';

		txtTracklist.text = out.toUpperCase();
		txtTracklist.screenCenter(X);
		txtTracklist.x -= FlxG.width * 0.35;

		#if !switch
		intendedScore = Highscore.getWeekScore(leWeek.fileName, curDifficulty);
		#end
	}
	override function destroy()
	{
		if(sprDifficulty!=null) FlxTween.cancelTweensOf(sprDifficulty);
		super.destroy();
	}
}