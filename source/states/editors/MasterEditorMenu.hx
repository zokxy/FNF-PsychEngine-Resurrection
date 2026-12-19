package states.editors;

import backend.WeekData;
import flixel.input.keyboard.FlxKey;

import objects.Character;

import states.MainMenuState;
import states.FreeplayState;

class MasterEditorMenu extends MusicBeatState
{
	static final quickKeys:Array<FlxKey> = [ONE, TWO, THREE, FOUR, FIVE, SIX, SEVEN, EIGHT, NINE];

	var options:Array<String> = [
		'Chart Editor',
		'Camera Editor',
		'Character Editor',
		'Stage Editor',
		'Week Editor',
		'Dialogue Editor',
		'Dialogue Portrait Editor',
		'Note Splash Editor'
	];
	private var grpTexts:FlxTypedGroup<Alphabet>;
	private var directories:Array<String> = [null];

	private static var curSelected:Int = 0;
	private var curDirectory:Int = 0;
	private var directoryTxt:FlxText;
	private var textBG:FlxSprite;

	override function create()
	{
		FlxG.camera.bgColor = FlxColor.BLACK;
		#if DISCORD_ALLOWED
		DiscordClient.changePresence("Editors Main Menu", null);
		#end

		var bg:FlxSprite = new FlxSprite().loadGraphic(Paths.image('menuDesat'));
		bg.scrollFactor.set();
		bg.color = 0xFF353535;
		bg.active = false;
		add(bg);

		grpTexts = new FlxTypedGroup<Alphabet>();
		add(grpTexts);

		curSelected = Std.int(FlxMath.bound(curSelected, 0, options.length - 1));
		for (i in 0...options.length)
		{
			var leText:Alphabet = new Alphabet(90, 320, options[i], true);
			leText.isMenuItem = true;
			leText.targetY = i - curSelected;
			grpTexts.add(leText);
			leText.snapToPosition();
		}

		var hintTxt:FlxText = new FlxText(10, 10, FlxG.width - 20, '1-${options.length}: Quick Open | Click/Wheel | Left/Right: Mod', 16);
		hintTxt.setFormat(Paths.font("vcr.ttf"), 16, FlxColor.WHITE, RIGHT, OUTLINE_FAST, FlxColor.BLACK);
		hintTxt.alpha = 0.7;
		hintTxt.scrollFactor.set();
		hintTxt.active = false;
		add(hintTxt);

		#if MODS_ALLOWED
		textBG = new FlxSprite(0, FlxG.height - 42).makeGraphic(1, 1, 0xFF000000);
		textBG.scale.set(FlxG.width, 42);
		textBG.updateHitbox();
		textBG.alpha = 0.6;
		textBG.active = false;
		add(textBG);

		directoryTxt = new FlxText(textBG.x, textBG.y + 4, FlxG.width, '', 32);
		directoryTxt.setFormat(Paths.font("vcr.ttf"), 32, FlxColor.WHITE, CENTER);
		directoryTxt.scrollFactor.set();
		directoryTxt.active = false;
		add(directoryTxt);

		for (folder in Mods.getModDirectories())
			directories.push(folder);

		var found:Int = directories.indexOf(Mods.currentModDirectory);
		if (found > -1) curDirectory = found;
		changeDirectory(0, true);
		#end
		changeSelection(0, true);

		FlxG.mouse.visible = true;
		super.create();
	}

	function openSelectedEditor():Void
	{
		switch(options[curSelected])
		{
			case 'Chart Editor':
				LoadingState.loadAndSwitchState(new ChartingState(), false);
			case 'Camera Editor':
				MusicBeatState.switchState(new CameraEditorState());
			case 'Character Editor':
				LoadingState.loadAndSwitchState(new CharacterEditorState(Character.DEFAULT_CHARACTER, false));
			case 'Stage Editor':
				LoadingState.loadAndSwitchState(new StageEditorState());
			case 'Week Editor':
				MusicBeatState.switchState(new WeekEditorState());
			case 'Dialogue Editor':
				LoadingState.loadAndSwitchState(new DialogueEditorState(), false);
			case 'Dialogue Portrait Editor':
				LoadingState.loadAndSwitchState(new DialogueCharacterEditorState(), false);
			case 'Note Splash Editor':
				MusicBeatState.switchState(new NoteSplashEditorState());
		}
		if (FlxG.sound.music != null) FlxG.sound.music.volume = 0;
		FreeplayState.destroyFreeplayVocals();
	}

	override function update(elapsed:Float)
	{
		if (controls.UI_UP_P)
			changeSelection(-1);
		if (controls.UI_DOWN_P)
			changeSelection(1);

		#if MODS_ALLOWED
		if (controls.UI_LEFT_P)
			changeDirectory(-1);
		if (controls.UI_RIGHT_P)
			changeDirectory(1);
		#end

		var overModBar:Bool = false;
		#if MODS_ALLOWED
		if (textBG != null && FlxG.mouse.screenY >= textBG.y)
		{
			overModBar = true;
			if (FlxG.mouse.justPressed)
				changeDirectory(1);
			else if (FlxG.mouse.justPressedRight)
				changeDirectory(-1);
			else if (FlxG.mouse.wheel != 0)
				changeDirectory(FlxG.mouse.wheel > 0 ? -1 : 1);
		}
		#end

		if (!overModBar)
		{
			if (FlxG.mouse.wheel != 0)
				changeSelection(FlxG.mouse.wheel > 0 ? -1 : 1);

			if (FlxG.mouse.justPressed)
			{
				var mx:Float = FlxG.mouse.screenX;
				var my:Float = FlxG.mouse.screenY;
				for (num => item in grpTexts.members)
				{
					if (item == null) continue;
					var w:Float = Math.max(item.width, 220);
					var h:Float = Math.max(item.height, 60);
					if (mx >= item.x && mx <= item.x + w && my >= item.y && my <= item.y + h)
					{
						if (curSelected == num)
						{
							openSelectedEditor();
							return;
						}
						changeSelection(num - curSelected);
						break;
					}
				}
			}
		}

		for (i in 0...Std.int(Math.min(quickKeys.length, options.length)))
		{
			if (FlxG.keys.checkStatus(quickKeys[i], JUST_PRESSED))
			{
				curSelected = i;
				openSelectedEditor();
				return;
			}
		}

		if (controls.BACK)
		{
			FlxG.mouse.visible = false;
			MusicBeatState.switchState(new MainMenuState());
			return;
		}

		if (controls.ACCEPT)
		{
			openSelectedEditor();
			return;
		}

		super.update(elapsed);
	}

	function changeSelection(change:Int = 0, silent:Bool = false)
	{
		if (!silent) FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
		curSelected = FlxMath.wrap(curSelected + change, 0, options.length - 1);

		for (num => item in grpTexts.members)
		{
			item.targetY = num - curSelected;
			item.alpha = (item.targetY == 0) ? 1 : 0.6;
		}
	}

	#if MODS_ALLOWED
	function changeDirectory(change:Int = 0, silent:Bool = false)
	{
		if (!silent) FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);

		curDirectory = FlxMath.wrap(curDirectory + change, 0, directories.length - 1);

		WeekData.setDirectoryFromWeek();
		if (directories[curDirectory] == null || directories[curDirectory].length < 1)
			directoryTxt.text = '< No Mod Directory Loaded >';
		else
		{
			Mods.currentModDirectory = directories[curDirectory];
			directoryTxt.text = '< Loaded Mod Directory: ' + Mods.currentModDirectory + ' >';
		}
		directoryTxt.text = directoryTxt.text.toUpperCase();
	}
	#end
}