package states;

import flixel.FlxObject;
import flixel.util.FlxSort;
import objects.Bar;

#if ACHIEVEMENTS_ALLOWED
class AchievementsMenuState extends MusicBeatState
{
	public var curSelected:Int = 0;

	public var options:Array<Dynamic> = [];
	public var grpOptions:FlxSpriteGroup;
	public var nameText:FlxText;
	public var descText:FlxText;
	public var progressTxt:FlxText;
	public var progressBar:Bar;
	public var countTxt:FlxText;

	var camFollow:FlxObject;
	var _lastSelected:Int = -1;
	var _lastMouseX:Float = 0;
	var _lastMouseY:Float = 0;

	var MAX_PER_ROW:Int = 4;

	override function create()
	{
		Paths.clearStoredMemory();
		Paths.clearUnusedMemory();

		#if DISCORD_ALLOWED
		DiscordClient.changePresence("Achievements Menu", null);
		#end

		for (achievement => data in Achievements.achievements)
		{
			var unlocked:Bool = Achievements.isUnlocked(achievement);
			if (data.hidden != true || unlocked)
				options.push(makeAchievement(achievement, data, unlocked, data.mod));
		}

		camFollow = new FlxObject(0, 0, 1, 1);
		add(camFollow);

		var menuBG:FlxSprite = new FlxSprite().loadGraphic(Paths.image('menuBGBlue'));
		menuBG.antialiasing = ClientPrefs.data.antialiasing;
		menuBG.setGraphicSize(Std.int(menuBG.width * 1.1));
		menuBG.updateHitbox();
		menuBG.screenCenter();
		menuBG.scrollFactor.set();
		menuBG.active = false;
		add(menuBG);

		grpOptions = new FlxSpriteGroup();
		grpOptions.scrollFactor.x = 0;

		options.sort(sortByID);
		var lockedGraphic = Paths.image('achievements/lockedachievement');
		var unknownGraphic = null;

		for (idx => option in options)
		{
			var hasAntialias:Bool = ClientPrefs.data.antialiasing;
			var graphic = lockedGraphic;
			if (option.unlocked)
			{
				#if MODS_ALLOWED Mods.currentModDirectory = option.mod; #end
				var image:String = 'achievements/' + option.name;
				if (Paths.fileExists('images/$image-pixel.png', IMAGE))
				{
					graphic = Paths.image('$image-pixel');
					hasAntialias = false;
				}
				else graphic = Paths.image(image);

				if (graphic == null)
				{
					if (unknownGraphic == null) unknownGraphic = Paths.image('unknownMod');
					graphic = unknownGraphic;
				}
			}

			var spr:FlxSprite = new FlxSprite(0, Math.floor(idx / MAX_PER_ROW) * 180).loadGraphic(graphic);
			spr.scrollFactor.x = 0;
			spr.screenCenter(X);
			spr.x += 180 * ((idx % MAX_PER_ROW) - MAX_PER_ROW / 2) + spr.width / 2 + 15;
			spr.ID = idx;
			spr.antialiasing = hasAntialias;
			spr.alpha = 0.6;
			spr.scale.set(0.92, 0.92);
			spr.active = false;
			grpOptions.add(spr);
		}
		#if MODS_ALLOWED Mods.loadTopMod(); #end

		var gridBox:FlxSprite = new FlxSprite(0, -30).makeGraphic(1, 1, FlxColor.BLACK);
		gridBox.scale.set(Math.max(200, grpOptions.width + 60), Math.max(200, grpOptions.height + 60));
		gridBox.updateHitbox();
		gridBox.alpha = 0.6;
		gridBox.scrollFactor.x = 0;
		gridBox.screenCenter(X);
		gridBox.active = false;
		add(gridBox);
		add(grpOptions);

		var bottomBox:FlxSprite = new FlxSprite(0, 570).makeGraphic(1, 1, FlxColor.BLACK);
		bottomBox.scale.set(FlxG.width, FlxG.height - bottomBox.y);
		bottomBox.updateHitbox();
		bottomBox.alpha = 0.6;
		bottomBox.scrollFactor.set();
		bottomBox.active = false;
		add(bottomBox);

		nameText = new FlxText(50, bottomBox.y + 10, FlxG.width - 100, "", 32);
		nameText.setFormat(Paths.font("vcr.ttf"), 32, FlxColor.WHITE, CENTER);
		nameText.scrollFactor.set();
		nameText.active = false;

		descText = new FlxText(50, nameText.y + 38, FlxG.width - 100, "", 24);
		descText.setFormat(Paths.font("vcr.ttf"), 24, FlxColor.WHITE, CENTER);
		descText.scrollFactor.set();
		descText.active = false;

		progressBar = new Bar(0, descText.y + 52);
		progressBar.screenCenter(X);
		progressBar.scrollFactor.set();
		progressBar.enabled = false;

		progressTxt = new FlxText(50, progressBar.y - 6, FlxG.width - 100, "", 32);
		progressTxt.setFormat(Paths.font("vcr.ttf"), 32, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		progressTxt.scrollFactor.set();
		progressTxt.borderSize = 2;
		progressTxt.active = false;

		countTxt = new FlxText(FlxG.width - 360, 12, 348, "", 20);
		countTxt.setFormat(Paths.font("vcr.ttf"), 20, FlxColor.WHITE, RIGHT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		countTxt.borderSize = 1.5;
		countTxt.scrollFactor.set();
		countTxt.active = false;

		add(progressBar);
		add(progressTxt);
		add(descText);
		add(nameText);
		add(countTxt);

		updateUnlockedCount();
		if (options.length > 0)
			_changeSelection(false);
		else
		{
			nameText.text = Language.getPhrase('no_achievements', 'No Achievements');
			progressBar.visible = progressTxt.visible = false;
		}

		super.create();

		FlxG.camera.follow(camFollow, null, 0.15);
		FlxG.camera.scroll.y = -FlxG.height;
		_lastMouseX = FlxG.mouse.screenX;
		_lastMouseY = FlxG.mouse.screenY;
	}

	public function updateUnlockedCount():Void
	{
		if (countTxt == null) return;
		var unlocked:Int = 0;
		for (opt in options)
			if (opt.unlocked) unlocked++;
		var pct:Int = options.length > 0 ? Math.round((unlocked / options.length) * 100) : 0;
		countTxt.text = 'Unlocked: $unlocked / ${options.length} ($pct%)';
	}

	function makeAchievement(achievement:String, data:Achievement, unlocked:Bool, mod:String = null)
	{
		return {
			name: achievement,
			displayName: unlocked ? Language.getPhrase('achievement_$achievement', data.name) : '???',
			description: Language.getPhrase('description_$achievement', data.description),
			curProgress: data.maxScore > 0 ? Achievements.getScore(achievement) : 0,
			maxProgress: data.maxScore > 0 ? data.maxScore : 0,
			decProgress: data.maxScore > 0 ? data.maxDecimals : 0,
			unlocked: unlocked,
			ID: data.ID,
			mod: mod
		};
	}

	public static function sortByID(Obj1:Dynamic, Obj2:Dynamic):Int
		return FlxSort.byValues(FlxSort.ASCENDING, Obj1.ID, Obj2.ID);

	function moveVertical(dir:Int):Void
	{
		var diff:Int = curSelected - (Math.floor(curSelected / MAX_PER_ROW) * MAX_PER_ROW);
		curSelected += dir * MAX_PER_ROW;
		if (curSelected < 0)
		{
			curSelected += Math.ceil(options.length / MAX_PER_ROW) * MAX_PER_ROW;
			if (curSelected >= options.length) curSelected -= MAX_PER_ROW;
		}
		if (curSelected >= options.length)
			curSelected = diff;

		_changeSelection();
	}

	var goingBack:Bool = false;
	override function update(elapsed:Float)
	{
		if (!goingBack && options.length > 0)
		{
			if (options.length > 1)
			{
				var add:Int = 0;
				if (controls.UI_LEFT_P) add = -1;
				else if (controls.UI_RIGHT_P) add = 1;

				if (add != 0)
				{
					var oldRow:Int = Math.floor(curSelected / MAX_PER_ROW);
					var rowSize:Int = Std.int(Math.min(MAX_PER_ROW, options.length - oldRow * MAX_PER_ROW));

					curSelected += add;
					var curRow:Int = Math.floor(curSelected / MAX_PER_ROW);
					if (curSelected >= options.length) curRow++;

					if (curRow != oldRow)
					{
						if (curRow < oldRow) curSelected += rowSize;
						else curSelected -= rowSize;
					}
					_changeSelection();
				}

				if (options.length > MAX_PER_ROW)
				{
					if (controls.UI_UP_P) moveVertical(-1);
					else if (controls.UI_DOWN_P) moveVertical(1);
					else if (FlxG.mouse.wheel != 0) moveVertical(FlxG.mouse.wheel > 0 ? -1 : 1);
				}

				var mouseMoved:Bool = (FlxG.mouse.screenX != _lastMouseX || FlxG.mouse.screenY != _lastMouseY);
				_lastMouseX = FlxG.mouse.screenX;
				_lastMouseY = FlxG.mouse.screenY;

				if (mouseMoved) FlxG.mouse.visible = true;

				if ((FlxG.mouse.justPressed || FlxG.mouse.justPressedRight) && FlxG.mouse.screenY < 570)
				{
					var mx:Float = FlxG.mouse.screenX;
					var my:Float = FlxG.mouse.screenY + FlxG.camera.scroll.y;
					for (i => spr in grpOptions.members)
					{
						if (spr != null && mx >= spr.x && mx <= spr.x + spr.width && my >= spr.y && my <= spr.y + spr.height)
						{
							if (curSelected != i)
							{
								curSelected = i;
								_changeSelection();
							}
							if (FlxG.mouse.justPressedRight && (options[curSelected].unlocked || options[curSelected].curProgress > 0))
								openSubState(new ResetAchievementSubstate());
							break;
						}
					}
				}
			}

			if (controls.RESET && (options[curSelected].unlocked || options[curSelected].curProgress > 0))
				openSubState(new ResetAchievementSubstate());
		}

		if (controls.BACK)
		{
			FlxG.mouse.visible = false;
			FlxG.sound.play(Paths.sound('cancelMenu'));
			MusicBeatState.switchState(new MainMenuState());
			goingBack = true;
		}
		super.update(elapsed);
	}

	public var barTween:FlxTween = null;
	function _changeSelection(playSound:Bool = true)
	{
		if (options.length == 0) return;
		if (playSound) FlxG.sound.play(Paths.sound('scrollMenu'));

		var cur = options[curSelected];
		var hasProgress:Bool = cur.maxProgress > 0;
		nameText.text = cur.displayName;
		descText.text = cur.description;
		progressTxt.visible = progressBar.visible = hasProgress;

		if (barTween != null) barTween.cancel();

		if (hasProgress)
		{
			var val1:Float = cur.curProgress;
			var val2:Float = cur.maxProgress;
			progressTxt.text = CoolUtil.floorDecimal(val1, cur.decProgress) + ' / ' + CoolUtil.floorDecimal(val2, cur.decProgress);

			barTween = FlxTween.tween(progressBar, {percent: (val1 / val2) * 100}, 0.4, {ease: FlxEase.quadOut,
				onComplete: function(_) progressBar.updateBar(),
				onUpdate: function(_) progressBar.updateBar()
			});
		}
		else progressBar.percent = 0;

		var maxRows:Int = Math.floor((grpOptions.members.length - 1) / MAX_PER_ROW);
		if (maxRows > 0)
		{
			var camY:Float = FlxG.height / 2 + (Math.floor(curSelected / MAX_PER_ROW) / maxRows) * Math.max(0, grpOptions.height - FlxG.height / 2 - 50) - 100;
			camFollow.setPosition(0, camY);
		}
		else camFollow.setPosition(0, grpOptions.members[curSelected].y + grpOptions.members[curSelected].height * 0.5 - 100);

		if (_lastSelected >= 0 && _lastSelected < grpOptions.members.length)
		{
			var prev = grpOptions.members[_lastSelected];
			if (prev != null)
			{
				prev.alpha = 0.6;
				prev.scale.set(0.92, 0.92);
			}
		}

		var next = grpOptions.members[curSelected];
		if (next != null)
		{
			next.alpha = 1;
			next.scale.set(1, 1);
		}
		_lastSelected = curSelected;
	}

	override function destroy()
	{
		if (barTween != null)
		{
			barTween.cancel();
			barTween = null;
		}
		super.destroy();
	}
}

class ResetAchievementSubstate extends MusicBeatSubstate
{
	var onYes:Bool = false;
	var yesText:Alphabet;
	var noText:Alphabet;

	public function new()
	{
		super();

		var bg:FlxSprite = new FlxSprite().makeGraphic(1, 1, FlxColor.BLACK);
		bg.scale.set(FlxG.width, FlxG.height);
		bg.updateHitbox();
		bg.alpha = 0;
		bg.scrollFactor.set();
		add(bg);
		FlxTween.tween(bg, {alpha: 0.6}, 0.35, {ease: FlxEase.quartInOut});

		var title:Alphabet = new Alphabet(0, 180, Language.getPhrase('reset_achievement', 'Reset Achievement:'), true);
		title.screenCenter(X);
		title.scrollFactor.set();
		add(title);

		var state:AchievementsMenuState = cast FlxG.state;
		var nameTxt:FlxText = new FlxText(50, title.y + 90, FlxG.width - 100, state.options[state.curSelected].displayName, 40);
		nameTxt.setFormat(Paths.font("vcr.ttf"), 40, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		nameTxt.scrollFactor.set();
		nameTxt.borderSize = 2;
		add(nameTxt);

		yesText = new Alphabet(0, nameTxt.y + 120, Language.getPhrase('Yes'), true);
		yesText.screenCenter(X);
		yesText.x -= 200;
		yesText.scrollFactor.set();
		for (letter in yesText.letters) letter.color = FlxColor.RED;
		add(yesText);

		noText = new Alphabet(0, nameTxt.y + 120, Language.getPhrase('No'), true);
		noText.screenCenter(X);
		noText.x += 200;
		noText.scrollFactor.set();
		add(noText);
		updateOptions(false);
	}

	override function update(elapsed:Float)
	{
		if (controls.BACK)
		{
			close();
			FlxG.sound.play(Paths.sound('cancelMenu'));
			return;
		}

		super.update(elapsed);

		if (controls.UI_LEFT_P || controls.UI_RIGHT_P)
		{
			onYes = !onYes;
			updateOptions();
		}

		if (controls.ACCEPT)
		{
			if (onYes)
			{
				var state:AchievementsMenuState = cast FlxG.state;
				var option:Dynamic = state.options[state.curSelected];

				Achievements.variables.remove(option.name);
				Achievements.achievementsUnlocked.remove(option.name);
				option.unlocked = false;
				option.curProgress = 0;
				option.displayName = state.nameText.text = '???';
				if (option.maxProgress > 0)
					state.progressTxt.text = '0 / ' + CoolUtil.floorDecimal(option.maxProgress, option.decProgress);

				var spr = state.grpOptions.members[state.curSelected];
				spr.loadGraphic(Paths.image('achievements/lockedachievement'));
				spr.antialiasing = ClientPrefs.data.antialiasing;

				if (state.progressBar.visible)
				{
					if (state.barTween != null) state.barTween.cancel();
					state.barTween = FlxTween.tween(state.progressBar, {percent: 0}, 0.4, {ease: FlxEase.quadOut,
						onComplete: function(_) state.progressBar.updateBar(),
						onUpdate: function(_) state.progressBar.updateBar()
					});
				}
				state.updateUnlockedCount();
				Achievements.save();
				FlxG.save.flush();

				FlxG.sound.play(Paths.sound('cancelMenu'));
			}
			close();
			return;
		}
	}

	function updateOptions(playSound:Bool = true)
	{
		yesText.alpha = onYes ? 1.0 : 0.6;
		yesText.scale.set(onYes ? 1 : 0.75, onYes ? 1 : 0.75);
		noText.alpha = onYes ? 0.6 : 1.0;
		noText.scale.set(onYes ? 0.75 : 1, onYes ? 0.75 : 1);
		if (playSound) FlxG.sound.play(Paths.sound('scrollMenu'));
	}
}
#end