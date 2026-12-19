package states.editors;

import backend.WeekData;

import flixel.util.FlxDestroyUtil;
import openfl.utils.Assets;
import openfl.net.FileReference;
import openfl.events.Event;
import openfl.events.IOErrorEvent;
import flash.net.FileFilter;
import lime.system.Clipboard;
import haxe.Json;

import objects.HealthIcon;
import objects.MenuCharacter;
import objects.MenuItem;

import states.editors.MasterEditorMenu;
import states.editors.content.Prompt;
import states.editors.content.PsychJsonPrinter;

typedef MenuCharUndo = {
	var slot:Int;
	var oldX:Int;
	var oldY:Int;
	var newX:Int;
	var newY:Int;
}

class WeekEditorState extends MusicBeatState implements PsychUIEventHandler.PsychUIEvent
{
	var txtWeekTitle:FlxText;
	var txtOffsets:FlxText;
	var bgSprite:FlxSprite;
	var lock:FlxSprite;
	var txtTracklist:FlxText;
	var grpWeekCharacters:FlxTypedGroup<MenuCharacter>;
	var weekThing:MenuItem;
	var missingFileText:FlxText;
	var statusTxt:FlxText;
	var statusTimer:Float = 0;

	public static var unsavedProgress:Bool = false;
	public static var weekFileName:String = 'week1';

	var weekFile:WeekFile = null;
	var _startOnMenuChar:Bool = false;

	var curCharSlot:Int = 0;
	var curMenuCharName:String = 'dad';
	var menuCharFile:MenuCharacterFile = null;
	var menuCharUnsaved:Bool = false;
	var dimOtherChars:Bool = true;
	var _updatingMenuCharUI:Bool = false;
	var _lastTab:String = 'Week';

	var _ignoreMouseThisFrame:Bool = false;
	var _prevMouseX:Float = 0;
	var _prevMouseY:Float = 0;
	var _isDraggingOffset:Bool = false;
	var _dragAccX:Float = 0;
	var _dragAccY:Float = 0;
	var _dragStartX:Int = 0;
	var _dragStartY:Int = 0;

	var _arrowDragging:Bool = false;
	var _arrowStartX:Int = 0;
	var _arrowStartY:Int = 0;
	var _holdingArrowsTime:Float = 0;
	var _holdingArrowsElapsed:Float = 0;

	var charUndoStack:Array<MenuCharUndo> = [];
	var charRedoStack:Array<MenuCharUndo> = [];

	public function new(weekFile:WeekFile = null, startOnMenuChar:Bool = false)
	{
		super();
		this._startOnMenuChar = startOnMenuChar;
		this.weekFile = WeekData.createWeekFile();
		if (weekFile != null) this.weekFile = weekFile;
		else weekFileName = 'week1';
	}

	override function create()
	{
		txtWeekTitle = new FlxText(FlxG.width * 0.7, 10, 0, "", 32);
		txtWeekTitle.setFormat(Paths.font("vcr.ttf"), 32, FlxColor.WHITE, RIGHT);
		txtWeekTitle.alpha = 0.7;

		txtOffsets = new FlxText(20, 10, 0, "", 28);
		txtOffsets.setFormat(Paths.font("vcr.ttf"), 28, FlxColor.LIME, LEFT);
		txtOffsets.visible = false;

		var ui_tex = Paths.getSparrowAtlas('campaign_menu_UI_assets');
		var bgYellow:FlxSprite = new FlxSprite(0, 56).makeGraphic(FlxG.width, 386, 0xFFF9CF51);
		bgSprite = new FlxSprite(0, 56);
		bgSprite.antialiasing = ClientPrefs.data.antialiasing;

		weekThing = new MenuItem(0, bgSprite.y + 396, weekFileName);
		weekThing.y += weekThing.height + 20;
		weekThing.antialiasing = ClientPrefs.data.antialiasing;
		add(weekThing);

		var blackBarThingie:FlxSprite = new FlxSprite().makeGraphic(FlxG.width, 56, FlxColor.BLACK);
		add(blackBarThingie);

		grpWeekCharacters = new FlxTypedGroup<MenuCharacter>();

		lock = new FlxSprite();
		lock.frames = ui_tex;
		lock.animation.addByPrefix('lock', 'lock');
		lock.animation.play('lock');
		lock.antialiasing = ClientPrefs.data.antialiasing;
		add(lock);

		missingFileText = new FlxText(0, 0, FlxG.width, "");
		missingFileText.setFormat(Paths.font("vcr.ttf"), 24, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		missingFileText.borderSize = 2;
		missingFileText.visible = false;
		add(missingFileText);

		var charArray:Array<String> = weekFile.weekCharacters;
		for (char in 0...3)
		{
			var weekCharacterThing:MenuCharacter = new MenuCharacter((FlxG.width * 0.25) * (1 + char) - 150, charArray[char]);
			weekCharacterThing.y += 70;
			grpWeekCharacters.add(weekCharacterThing);
		}

		add(bgYellow);
		add(bgSprite);
		add(grpWeekCharacters);

		var tracksSprite:FlxSprite = new FlxSprite(FlxG.width * 0.07, bgSprite.y + 435).loadGraphic(Paths.image('Menu_Tracks'));
		tracksSprite.antialiasing = ClientPrefs.data.antialiasing;
		add(tracksSprite);

		txtTracklist = new FlxText(FlxG.width * 0.05, tracksSprite.y + 60, 0, "", 32);
		txtTracklist.alignment = CENTER;
		txtTracklist.font = Paths.font("vcr.ttf");
		txtTracklist.color = 0xFFe55777;
		add(txtTracklist);
		add(txtWeekTitle);
		add(txtOffsets);

		statusTxt = new FlxText(16, FlxG.height - 28, 700, '', 16);
		statusTxt.setFormat(Paths.font("vcr.ttf"), 16, FlxColor.YELLOW, LEFT, OUTLINE_FAST, FlxColor.BLACK);
		statusTxt.borderSize = 1;
		statusTxt.scrollFactor.set();
		add(statusTxt);

		addEditorBox();
		reloadAllShit();
		loadMenuCharForSlot(0, false);

		if (_startOnMenuChar)
		{
			UI_box.selectedName = 'Menu Char';
			onTabChanged('Menu Char');
		}

		FlxG.mouse.visible = true;
		_prevMouseX = FlxG.mouse.screenX;
		_prevMouseY = FlxG.mouse.screenY;

		super.create();
	}

	override function destroy()
	{
		ClientPrefs.toggleVolumeKeys(true);
		cleanupCharFileRef();
		super.destroy();
	}

	function showStatus(msg:String, color:FlxColor = FlxColor.YELLOW):Void
	{
		if (statusTxt == null) return;
		statusTxt.text = msg;
		statusTxt.color = color;
		statusTxt.alpha = 1;
		statusTimer = 2.8;
	}

	var UI_box:PsychUIBox;
	function addEditorBox()
	{
		UI_box = new PsychUIBox(FlxG.width - 310, FlxG.height - 395, 300, 385, ['Week', 'Other', 'Menu Char']);
		UI_box.scrollFactor.set();
		add(UI_box);
		addWeekUI();
		addOtherUI();
		addMenuCharUI();

		UI_box.selectedName = 'Week';
		_lastTab = 'Week';

		var loadWeekButton:PsychUIButton = new PsychUIButton(0, 650, "Load Week", function() loadWeek());
		loadWeekButton.screenCenter(X);
		loadWeekButton.x -= 120;
		add(loadWeekButton);

		var freeplayButton:PsychUIButton = new PsychUIButton(0, 650, "Freeplay", function() MusicBeatState.switchState(new WeekEditorFreeplayState(weekFile)));
		freeplayButton.screenCenter(X);
		add(freeplayButton);

		var saveWeekButton:PsychUIButton = new PsychUIButton(0, 650, "Save Week", function() saveWeek(weekFile));
		saveWeekButton.screenCenter(X);
		saveWeekButton.x += 120;
		add(saveWeekButton);
	}

	var weekDropDown:PsychUIDropDownMenu;
	var songsInputText:PsychUIInputText;
	var backgroundInputText:PsychUIInputText;
	var displayNameInputText:PsychUIInputText;
	var weekNameInputText:PsychUIInputText;
	var weekFileInputText:PsychUIInputText;

	var opponentInputText:PsychUIInputText;
	var boyfriendInputText:PsychUIInputText;
	var girlfriendInputText:PsychUIInputText;

	var hideCheckbox:PsychUICheckBox;

	function scanJsonList(folder:String):Array<String>
	{
		var list:Array<String> = [];
		#if sys
		for (dir in Mods.directoriesWithFile(Paths.getSharedPath(), folder))
		{
			if (!FileSystem.exists(dir) || !FileSystem.isDirectory(dir)) continue;
			for (file in FileSystem.readDirectory(dir))
			{
				if (file.toLowerCase().endsWith('.json'))
				{
					var name:String = file.substr(0, file.length - 5);
					if (name.length > 0 && !list.contains(name))
						list.push(name);
				}
			}
		}
		#end
		if (list.length < 1) list.push('');
		return list;
	}

	function loadWeekByName(name:String):Void
	{
		if (name == null || name.trim().length == 0) return;
		var rel:String = 'weeks/$name.json';
		var raw:String = null;
		try
		{
			#if MODS_ALLOWED
			var modPath:String = Paths.modFolders(rel);
			if (FileSystem.exists(modPath)) raw = File.getContent(modPath);
			#end
			if (raw == null)
			{
				var path:String = Paths.getPath(rel, TEXT, null, true);
				#if sys
				if (path != null && FileSystem.exists(path)) raw = File.getContent(path);
				#else
				if (path != null && Assets.exists(path)) raw = Assets.getText(path);
				#end
			}
		}
		catch (e:Dynamic) {}

		if (raw == null)
		{
			showStatus('Week not found: $name', FlxColor.RED);
			return;
		}

		var parsed:WeekFile = cast Json.parse(raw);
		if (parsed != null && parsed.weekCharacters != null && parsed.weekName != null)
		{
			weekFile = parsed;
			weekFileName = name;
			unsavedProgress = false;
			reloadAllShit();
			loadMenuCharForSlot(curCharSlot, false);
			showStatus('Loaded week: $name', FlxColor.LIME);
		}
	}

	function addWeekUI()
	{
		var tab_group = UI_box.getTab('Week').menu;

		weekDropDown = new PsychUIDropDownMenu(10, 20, scanJsonList('weeks/'), function(id:Int, name:String)
		{
			loadWeekByName(name);
		}, 165);

		var newWeekBtn:PsychUIButton = new PsychUIButton(203, 20, 'New Week', function()
		{
			weekFile = WeekData.createWeekFile();
			weekFileName = 'new_week';
			unsavedProgress = true;
			reloadAllShit();
			loadMenuCharForSlot(curCharSlot, false);
			showStatus('Created new week template');
		}, 82);

		songsInputText = new PsychUIInputText(10, 62, 275, '', 8);

		opponentInputText = new PsychUIInputText(10, 104, 88, '', 8);
		boyfriendInputText = new PsychUIInputText(103, 104, 88, '', 8);
		girlfriendInputText = new PsychUIInputText(196, 104, 88, '', 8);

		backgroundInputText = new PsychUIInputText(10, 146, 155, '', 8);
		weekFileInputText = new PsychUIInputText(175, 146, 110, '', 8);

		displayNameInputText = new PsychUIInputText(10, 188, 275, '', 8);
		weekNameInputText = new PsychUIInputText(10, 230, 275, '', 8);

		hideCheckbox = new PsychUICheckBox(10, 260, "Hide Week from Story Mode?", 160);
		hideCheckbox.onClick = function()
		{
			weekFile.hideStoryMode = hideCheckbox.checked;
			unsavedProgress = true;
		};

		var editOppBtn:PsychUIButton = new PsychUIButton(10, 294, 'Edit Opp', function() openSlotInMenuChar(0), 88);
		var editBfBtn:PsychUIButton = new PsychUIButton(103, 294, 'Edit BF', function() openSlotInMenuChar(1), 88);
		var editGfBtn:PsychUIButton = new PsychUIButton(196, 294, 'Edit GF', function() openSlotInMenuChar(2), 88);

		var hint:FlxText = new FlxText(10, 328, 275, 'Ctrl+S: Quick Save Week | Click Char to Edit');
		hint.alpha = 0.7;

		tab_group.add(new FlxText(10, 4, 150, 'Load Existing Week:'));
		tab_group.add(new FlxText(songsInputText.x, songsInputText.y - 16, 0, 'Songs (comma separated):'));
		tab_group.add(new FlxText(opponentInputText.x, opponentInputText.y - 16, 0, 'Characters (Opp / BF / GF):'));
		tab_group.add(new FlxText(backgroundInputText.x, backgroundInputText.y - 16, 0, 'Background Asset:'));
		tab_group.add(new FlxText(weekFileInputText.x, weekFileInputText.y - 16, 0, 'Week File:'));
		tab_group.add(new FlxText(displayNameInputText.x, displayNameInputText.y - 16, 0, 'Display Name:'));
		tab_group.add(new FlxText(weekNameInputText.x, weekNameInputText.y - 16, 0, 'Week Name (Reset Score Menu):'));

		tab_group.add(newWeekBtn);
		tab_group.add(songsInputText);
		tab_group.add(opponentInputText);
		tab_group.add(boyfriendInputText);
		tab_group.add(girlfriendInputText);
		tab_group.add(backgroundInputText);
		tab_group.add(weekFileInputText);
		tab_group.add(displayNameInputText);
		tab_group.add(weekNameInputText);
		tab_group.add(hideCheckbox);
		tab_group.add(editOppBtn);
		tab_group.add(editBfBtn);
		tab_group.add(editGfBtn);
		tab_group.add(hint);
		tab_group.add(weekDropDown);
	}

	var weekBeforeInputText:PsychUIInputText;
	var difficultiesInputText:PsychUIInputText;
	var lockedCheckbox:PsychUICheckBox;
	var hiddenUntilUnlockCheckbox:PsychUICheckBox;

	function addOtherUI()
	{
		var tab_group = UI_box.getTab('Other').menu;

		lockedCheckbox = new PsychUICheckBox(10, 25, "Week starts Locked", 140);
		lockedCheckbox.onClick = function()
		{
			weekFile.startUnlocked = !lockedCheckbox.checked;
			lock.visible = lockedCheckbox.checked;
			hiddenUntilUnlockCheckbox.alpha = 0.4 + 0.6 * (lockedCheckbox.checked ? 1 : 0);
			unsavedProgress = true;
		};

		hiddenUntilUnlockCheckbox = new PsychUICheckBox(10, 52, "Hidden until Unlocked", 150);
		hiddenUntilUnlockCheckbox.onClick = function()
		{
			weekFile.hiddenUntilUnlocked = hiddenUntilUnlockCheckbox.checked;
			unsavedProgress = true;
		};
		hiddenUntilUnlockCheckbox.alpha = 0.4;

		weekBeforeInputText = new PsychUIInputText(10, 110, 180, '', 8);
		difficultiesInputText = new PsychUIInputText(10, 168, 265, '', 8);

		tab_group.add(new FlxText(weekBeforeInputText.x, weekBeforeInputText.y - 28, 265, 'Week File name of the Week you have\nto finish for Unlocking:'));
		tab_group.add(new FlxText(difficultiesInputText.x, difficultiesInputText.y - 18, 0, 'Difficulties:'));
		tab_group.add(new FlxText(difficultiesInputText.x, difficultiesInputText.y + 22, 265, 'Default difficulties are "Easy, Normal, Hard"\nwithout quotes.'));
		tab_group.add(weekBeforeInputText);
		tab_group.add(difficultiesInputText);
		tab_group.add(hiddenUntilUnlockCheckbox);
		tab_group.add(lockedCheckbox);
	}

	var slotBtns:Array<PsychUIButton> = [];
	var menuCharDropDown:PsychUIDropDownMenu;
	var mcFileInput:PsychUIInputText;
	var mcImageInput:PsychUIInputText;
	var mcIdleInput:PsychUIInputText;
	var mcConfirmInput:PsychUIInputText;
	var mcScaleStepper:PsychUINumericStepper;
	var mcOffXStepper:PsychUINumericStepper;
	var mcOffYStepper:PsychUINumericStepper;
	var mcFlipXCheck:PsychUICheckBox;
	var mcAACheck:PsychUICheckBox;
	var mcDimCheck:PsychUICheckBox;

	function defaultMenuCharFile(slot:Int):MenuCharacterFile
	{
		return switch (slot)
		{
			case 1:
				{
					image: 'Menu_BF',
					scale: 0.9,
					position: [0, 0],
					idle_anim: 'M BF Idle',
					confirm_anim: 'M bf HEY',
					flipX: false,
					antialiasing: true
				};
			case 2:
				{
					image: 'Menu_GF',
					scale: 1,
					position: [0, 0],
					idle_anim: 'M GF Idle',
					confirm_anim: 'M GF Idle',
					flipX: false,
					antialiasing: true
				};
			default:
				{
					image: 'Menu_Dad',
					scale: 1,
					position: [0, 0],
					idle_anim: 'M Dad Idle',
					confirm_anim: 'M Dad Idle',
					flipX: false,
					antialiasing: true
				};
		}
	}

	function readMenuCharJson(name:String):MenuCharacterFile
	{
		if (name == null || name.trim().length == 0) return null;
		var rel:String = 'images/menucharacters/$name.json';
		var raw:String = null;
		try
		{
			#if MODS_ALLOWED
			var modPath:String = Paths.modFolders(rel);
			if (FileSystem.exists(modPath)) raw = File.getContent(modPath);
			#end
			if (raw == null)
			{
				var path:String = Paths.getPath(rel, TEXT, null, true);
				#if sys
				if (path != null && FileSystem.exists(path)) raw = File.getContent(path);
				#else
				if (path != null && Assets.exists(path)) raw = Assets.getText(path);
				#end
			}
		}
		catch (e:Dynamic) {}

		if (raw == null) return null;
		var parsed:MenuCharacterFile = cast Json.parse(raw);
		if (parsed == null || parsed.image == null) return null;
		if (parsed.position == null || parsed.position.length < 2) parsed.position = [0, 0];
		if (Math.isNaN(parsed.scale) || parsed.scale <= 0) parsed.scale = 1;
		return parsed;
	}

	function openSlotInMenuChar(slot:Int):Void
	{
		UI_box.selectedName = 'Menu Char';
		onTabChanged('Menu Char');
		loadMenuCharForSlot(slot, true);
	}

	function loadMenuCharForSlot(slot:Int, syncUI:Bool = true):Void
	{
		flushCharArrowUndo();
		curCharSlot = Std.int(FlxMath.bound(slot, 0, 2));
		var slotName:String = (weekFile.weekCharacters[curCharSlot] != null) ? weekFile.weekCharacters[curCharSlot].trim() : '';
		var loaded:MenuCharacterFile = readMenuCharJson(slotName);
		if (loaded != null)
		{
			menuCharFile = loaded;
			curMenuCharName = slotName;
		}
		else
		{
			menuCharFile = defaultMenuCharFile(curCharSlot);
			curMenuCharName = slotName.length > 0 ? slotName : ['dad', 'bf', 'gf'][curCharSlot];
		}
		menuCharUnsaved = false;

		if (syncUI)
		{
			syncMenuCharUI();
			updateSlotHighlight();
			reloadSelectedMenuChar(false);
		}
	}

	function syncMenuCharUI():Void
	{
		if (mcFileInput == null || menuCharFile == null) return;
		_updatingMenuCharUI = true;
		mcFileInput.text = curMenuCharName;
		mcImageInput.text = menuCharFile.image != null ? menuCharFile.image : '';
		mcIdleInput.text = menuCharFile.idle_anim != null ? menuCharFile.idle_anim : '';
		mcConfirmInput.text = menuCharFile.confirm_anim != null ? menuCharFile.confirm_anim : '';
		mcScaleStepper.value = menuCharFile.scale;
		mcOffXStepper.value = Math.round(menuCharFile.position[0]);
		mcOffYStepper.value = Math.round(menuCharFile.position[1]);
		mcFlipXCheck.checked = (menuCharFile.flipX == true);
		mcAACheck.checked = (menuCharFile.antialiasing != false);
		if (menuCharDropDown != null && menuCharDropDown.list.contains(curMenuCharName))
			menuCharDropDown.selectedLabel = curMenuCharName;

		for (i => btn in slotBtns)
		{
			var active:Bool = (i == curCharSlot);
			btn.normalStyle.bgColor = active ? 0xFF2B6CB0 : 0xFF555555;
			btn.normalStyle.textColor = FlxColor.WHITE;
		}
		_updatingMenuCharUI = false;
		updateMenuCharOffsetDisplay();
	}

	function updateSlotHighlight():Void
	{
		var inMenuChar:Bool = (UI_box != null && UI_box.selectedName == 'Menu Char');
		txtOffsets.visible = inMenuChar;
		for (i in 0...grpWeekCharacters.length)
		{
			var ch:MenuCharacter = grpWeekCharacters.members[i];
			if (ch == null) continue;
			if (!inMenuChar)
				ch.alpha = 1;
			else
				ch.alpha = (i == curCharSlot || !dimOtherChars) ? 1 : 0.28;
		}
	}

	function reloadSelectedMenuChar(showError:Bool = true):Void
	{
		if (menuCharFile == null) return;
		var char:MenuCharacter = grpWeekCharacters.members[curCharSlot];
		if (char == null) return;

		var img:String = menuCharFile.image != null ? menuCharFile.image.trim() : '';
		if (img.length == 0 || !Paths.fileExists('images/menucharacters/' + img + '.png', IMAGE) || !Paths.fileExists('images/menucharacters/' + img + '.xml', TEXT))
		{
			if (showError) showStatus('Missing menucharacters/$img (.png/.xml)', FlxColor.RED);
			return;
		}

		char.visible = true;
		char.frames = Paths.getSparrowAtlas('menucharacters/' + img);
		if (menuCharFile.idle_anim != null && menuCharFile.idle_anim.length > 0)
			char.animation.addByPrefix('idle', menuCharFile.idle_anim, 24);
		if (menuCharFile.confirm_anim != null && menuCharFile.confirm_anim.length > 0)
			char.animation.addByPrefix('confirm', menuCharFile.confirm_anim, 24, false);

		char.flipX = (menuCharFile.flipX == true);
		char.antialiasing = (menuCharFile.antialiasing != false && ClientPrefs.data.antialiasing);
		char.scale.set(menuCharFile.scale, menuCharFile.scale);
		char.updateHitbox();
		if (char.animation.exists('idle')) char.animation.play('idle', true);
		applyMenuCharOffset(Math.round(menuCharFile.position[0]), Math.round(menuCharFile.position[1]), false);
		updateSlotHighlight();
	}

	function applyMenuCharOffset(ox:Int, oy:Int, markDirty:Bool = true):Void
	{
		if (menuCharFile == null) return;
		menuCharFile.position[0] = ox;
		menuCharFile.position[1] = oy;
		var char:MenuCharacter = grpWeekCharacters.members[curCharSlot];
		if (char != null) char.offset.set(ox, oy);

		_updatingMenuCharUI = true;
		if (mcOffXStepper != null) mcOffXStepper.value = ox;
		if (mcOffYStepper != null) mcOffYStepper.value = oy;
		_updatingMenuCharUI = false;

		if (markDirty) menuCharUnsaved = true;
		updateMenuCharOffsetDisplay();
	}

	function updateMenuCharOffsetDisplay():Void
	{
		if (txtOffsets == null || menuCharFile == null) return;
		var slotLabel:String = ['OPP', 'BF', 'GF'][curCharSlot];
		txtOffsets.text = '$slotLabel ($curMenuCharName): [${Math.round(menuCharFile.position[0])}, ${Math.round(menuCharFile.position[1])}]';
	}

	function pushCharUndo(slot:Int, oldX:Int, oldY:Int, newX:Int, newY:Int):Void
	{
		if (oldX == newX && oldY == newY) return;
		charUndoStack.push({slot: slot, oldX: oldX, oldY: oldY, newX: newX, newY: newY});
		if (charUndoStack.length > 50) charUndoStack.shift();
		charRedoStack = [];
	}

	function flushCharArrowUndo():Void
	{
		if (!_arrowDragging || menuCharFile == null) return;
		_arrowDragging = false;
		pushCharUndo(curCharSlot, _arrowStartX, _arrowStartY, Math.round(menuCharFile.position[0]), Math.round(menuCharFile.position[1]));
	}

	function undoCharOffset():Void
	{
		flushCharArrowUndo();
		if (charUndoStack.length == 0)
		{
			showStatus('Nothing to undo');
			return;
		}
		var entry = charUndoStack.pop();
		charRedoStack.push(entry);
		if (entry.slot != curCharSlot) loadMenuCharForSlot(entry.slot, true);
		applyMenuCharOffset(entry.oldX, entry.oldY, true);
		showStatus('Undo offset: [${entry.oldX}, ${entry.oldY}]');
	}

	function redoCharOffset():Void
	{
		flushCharArrowUndo();
		if (charRedoStack.length == 0)
		{
			showStatus('Nothing to redo');
			return;
		}
		var entry = charRedoStack.pop();
		charUndoStack.push(entry);
		if (entry.slot != curCharSlot) loadMenuCharForSlot(entry.slot, true);
		applyMenuCharOffset(entry.newX, entry.newY, true);
		showStatus('Redo offset: [${entry.newX}, ${entry.newY}]');
	}

	function syncSlotNameToWeek(charName:String):Void
	{
		weekFile.weekCharacters[curCharSlot] = charName;
		if (curCharSlot == 0 && opponentInputText != null) opponentInputText.text = charName;
		else if (curCharSlot == 1 && boyfriendInputText != null) boyfriendInputText.text = charName;
		else if (curCharSlot == 2 && girlfriendInputText != null) girlfriendInputText.text = charName;
		unsavedProgress = true;
	}

	function addMenuCharUI()
	{
		var tab_group = UI_box.getTab('Menu Char').menu;
		slotBtns = [];
		var labels:Array<String> = ['Opp (1)', 'BF (2)', 'GF (3)'];
		for (i in 0...3)
		{
			var idx:Int = i;
			var btn:PsychUIButton = new PsychUIButton(10 + i * 93, 10, labels[i], function()
			{
				loadMenuCharForSlot(idx, true);
			}, 88);
			slotBtns.push(btn);
			tab_group.add(btn);
		}

		menuCharDropDown = new PsychUIDropDownMenu(10, 52, scanJsonList('images/menucharacters/'), function(id:Int, name:String)
		{
			if (_updatingMenuCharUI || name == null || name.length == 0) return;
			var loaded = readMenuCharJson(name);
			if (loaded != null)
			{
				menuCharFile = loaded;
				curMenuCharName = name;
				menuCharUnsaved = false;
				syncSlotNameToWeek(name);
				syncMenuCharUI();
				reloadSelectedMenuChar();
				showStatus('Loaded char: $name');
			}
		}, 135);

		mcFileInput = new PsychUIInputText(174, 52, 111, curMenuCharName, 8);

		mcImageInput = new PsychUIInputText(10, 94, 185, '', 8);
		var reloadBtn:PsychUIButton = new PsychUIButton(203, 92, 'Reload', function()
		{
			reloadSelectedMenuChar(true);
		}, 82);

		mcIdleInput = new PsychUIInputText(10, 136, 132, '', 8);
		mcConfirmInput = new PsychUIInputText(152, 136, 133, '', 8);

		mcScaleStepper = new PsychUINumericStepper(10, 178, 0.05, 1, 0.1, 30, 2, 75);

		mcFlipXCheck = new PsychUICheckBox(105, 178, 'Flip X', 60, function()
		{
			if (_updatingMenuCharUI || menuCharFile == null) return;
			menuCharFile.flipX = mcFlipXCheck.checked;
			grpWeekCharacters.members[curCharSlot].flipX = mcFlipXCheck.checked;
			menuCharUnsaved = true;
		});

		mcAACheck = new PsychUICheckBox(182, 178, 'Antialiasing', 95, function()
		{
			if (_updatingMenuCharUI || menuCharFile == null) return;
			menuCharFile.antialiasing = mcAACheck.checked;
			grpWeekCharacters.members[curCharSlot].antialiasing = (mcAACheck.checked && ClientPrefs.data.antialiasing);
			menuCharUnsaved = true;
		});

		mcDimCheck = new PsychUICheckBox(10, 212, 'Dim Others', 110, function()
		{
			dimOtherChars = mcDimCheck.checked;
			updateSlotHighlight();
		});
		mcDimCheck.checked = true;

		var testConfirmBtn:PsychUIButton = new PsychUIButton(152, 210, 'Test Confirm (Space)', function()
		{
			var ch:MenuCharacter = grpWeekCharacters.members[curCharSlot];
			if (ch != null && ch.animation.exists('confirm'))
				ch.animation.play('confirm', true);
			else if (ch != null && ch.animation.exists('idle'))
				ch.animation.play('idle', true);
		}, 133);

		mcOffXStepper = new PsychUINumericStepper(10, 250, 5, 0, -2000, 2000, 0, 80);
		mcOffYStepper = new PsychUINumericStepper(100, 250, 5, 0, -2000, 2000, 0, 80);
		var resetOffBtn:PsychUIButton = new PsychUIButton(195, 248, 'Reset [0,0]', function()
		{
			if (menuCharFile == null) return;
			pushCharUndo(curCharSlot, Math.round(menuCharFile.position[0]), Math.round(menuCharFile.position[1]), 0, 0);
			applyMenuCharOffset(0, 0, true);
		}, 90);

		var loadCharBtn:PsychUIButton = new PsychUIButton(10, 286, 'Load Char', loadMenuCharFile, 88);
		var saveCharBtn:PsychUIButton = new PsychUIButton(103, 286, 'Save As...', saveMenuCharAs, 88);
		var quickSaveBtn:PsychUIButton = new PsychUIButton(196, 286, 'Quick Save', quickSaveMenuChar, 89);
		quickSaveBtn.normalStyle.bgColor = 0xFF2F855A;
		quickSaveBtn.normalStyle.textColor = FlxColor.WHITE;

		var hint:FlxText = new FlxText(10, 318, 275, 'RMB/Arrows: Offset | Ctrl+Z/Y: Undo\nCtrl+S: Quick Save Char | Ctrl+R: Reset');
		hint.alpha = 0.7;

		tab_group.add(new FlxText(10, 36, 130, 'Preset JSON:'));
		tab_group.add(new FlxText(174, 36, 110, 'Char File Name:'));
		tab_group.add(new FlxText(10, 78, 150, 'Image (menucharacters/):'));
		tab_group.add(new FlxText(10, 120, 130, 'Idle XML Anim:'));
		tab_group.add(new FlxText(152, 120, 130, 'Confirm XML Anim:'));
		tab_group.add(new FlxText(10, 162, 75, 'Scale:'));
		tab_group.add(new FlxText(10, 234, 80, 'Offset X:'));
		tab_group.add(new FlxText(100, 234, 80, 'Offset Y:'));

		tab_group.add(mcFileInput);
		tab_group.add(mcImageInput);
		tab_group.add(reloadBtn);
		tab_group.add(mcIdleInput);
		tab_group.add(mcConfirmInput);
		tab_group.add(mcScaleStepper);
		tab_group.add(mcFlipXCheck);
		tab_group.add(mcAACheck);
		tab_group.add(mcDimCheck);
		tab_group.add(testConfirmBtn);
		tab_group.add(mcOffXStepper);
		tab_group.add(mcOffYStepper);
		tab_group.add(resetOffBtn);
		tab_group.add(loadCharBtn);
		tab_group.add(saveCharBtn);
		tab_group.add(quickSaveBtn);
		tab_group.add(hint);
		tab_group.add(menuCharDropDown);
	}

	function onTabChanged(tabName:String):Void
	{
		_lastTab = tabName;
		if (tabName == 'Menu Char')
		{
			loadMenuCharForSlot(curCharSlot, true);
		}
		else
		{
			flushCharArrowUndo();
			updateSlotHighlight();
			for (i in 0...grpWeekCharacters.length)
			{
				var ch = grpWeekCharacters.members[i];
				if (ch != null)
				{
					ch.character = '';
					ch.changeCharacter(weekFile.weekCharacters[i]);
				}
			}
		}
	}

	function reloadAllShit()
	{
		var weekString:String = (weekFile.songs != null && weekFile.songs.length > 0) ? weekFile.songs[0][0] : '';
		for (i in 1...weekFile.songs.length)
			weekString += ', ' + weekFile.songs[i][0];

		songsInputText.text = weekString;
		backgroundInputText.text = weekFile.weekBackground;
		displayNameInputText.text = weekFile.storyName;
		weekNameInputText.text = weekFile.weekName;
		weekFileInputText.text = weekFileName;

		opponentInputText.text = weekFile.weekCharacters[0];
		boyfriendInputText.text = weekFile.weekCharacters[1];
		girlfriendInputText.text = weekFile.weekCharacters[2];

		hideCheckbox.checked = weekFile.hideStoryMode;
		weekBeforeInputText.text = weekFile.weekBefore;

		difficultiesInputText.text = (weekFile.difficulties != null) ? weekFile.difficulties : '';

		lockedCheckbox.checked = !weekFile.startUnlocked;
		lock.visible = lockedCheckbox.checked;

		hiddenUntilUnlockCheckbox.checked = weekFile.hiddenUntilUnlocked;
		hiddenUntilUnlockCheckbox.alpha = 0.4 + 0.6 * (lockedCheckbox.checked ? 1 : 0);

		if (weekDropDown != null)
		{
			weekDropDown.list = scanJsonList('weeks/');
			if (weekDropDown.list.contains(weekFileName))
				weekDropDown.selectedLabel = weekFileName;
		}

		reloadBG();
		reloadWeekThing();
		updateText();
	}

	function updateText()
	{
		for (i in 0...grpWeekCharacters.length)
			grpWeekCharacters.members[i].changeCharacter(weekFile.weekCharacters[i]);

		var out:String = '';
		for (i in 0...weekFile.songs.length)
			out += weekFile.songs[i][0] + '\n';

		txtTracklist.text = out.toUpperCase();
		txtTracklist.screenCenter(X);
		txtTracklist.x -= FlxG.width * 0.35;

		txtWeekTitle.text = weekFile.storyName.toUpperCase();
		txtWeekTitle.x = FlxG.width - (txtWeekTitle.width + 10);
	}

	function reloadBG()
	{
		bgSprite.visible = true;
		var assetName:String = weekFile.weekBackground;

		var isMissing:Bool = true;
		if (assetName != null && assetName.length > 0)
		{
			if (Paths.fileExists('images/menubackgrounds/menu_' + assetName + '.png', IMAGE))
			{
				bgSprite.loadGraphic(Paths.image('menubackgrounds/menu_' + assetName));
				isMissing = false;
			}
		}

		if (isMissing)
			bgSprite.visible = false;
	}

	function reloadWeekThing()
	{
		weekThing.visible = true;
		missingFileText.visible = false;
		var assetName:String = weekFileInputText != null ? weekFileInputText.text.trim() : weekFileName;

		var isMissing:Bool = true;
		if (assetName != null && assetName.length > 0)
		{
			if (Paths.fileExists('images/storymenu/' + assetName + '.png', IMAGE))
			{
				weekThing.loadGraphic(Paths.image('storymenu/' + assetName));
				isMissing = false;
			}
		}

		if (isMissing)
		{
			weekThing.visible = false;
			missingFileText.visible = true;
			missingFileText.text = 'MISSING FILE: images/storymenu/' + assetName + '.png';
		}
		recalculateStuffPosition();

		#if DISCORD_ALLOWED
		DiscordClient.changePresence("Week Editor", "Editing: " + weekFileName);
		#end
	}

	public function UIEvent(id:String, sender:Dynamic)
	{
		if (id == PsychUIButton.CLICK_EVENT || id == PsychUIDropDownMenu.CLICK_EVENT || id == PsychUIBox.CLICK_EVENT || id == PsychUICheckBox.CLICK_EVENT)
			_ignoreMouseThisFrame = true;

		if (id == PsychUIBox.CLICK_EVENT && sender == UI_box && UI_box.selectedName != _lastTab)
			onTabChanged(UI_box.selectedName);

		if (id == PsychUIInputText.CHANGE_EVENT && (sender is PsychUIInputText))
		{
			if (_updatingMenuCharUI) return;

			if (sender == weekFileInputText)
			{
				weekFileName = weekFileInputText.text.trim();
				unsavedProgress = true;
				reloadWeekThing();
			}
			else if (sender == opponentInputText || sender == boyfriendInputText || sender == girlfriendInputText)
			{
				weekFile.weekCharacters[0] = opponentInputText.text.trim();
				weekFile.weekCharacters[1] = boyfriendInputText.text.trim();
				weekFile.weekCharacters[2] = girlfriendInputText.text.trim();
				unsavedProgress = true;
				updateText();
			}
			else if (sender == backgroundInputText)
			{
				weekFile.weekBackground = backgroundInputText.text.trim();
				unsavedProgress = true;
				reloadBG();
			}
			else if (sender == displayNameInputText)
			{
				weekFile.storyName = displayNameInputText.text.trim();
				unsavedProgress = true;
				updateText();
			}
			else if (sender == weekNameInputText)
			{
				weekFile.weekName = weekNameInputText.text.trim();
				unsavedProgress = true;
			}
			else if (sender == songsInputText)
			{
				var splittedText:Array<String> = songsInputText.text.trim().split(',');
				for (i in 0...splittedText.length)
					splittedText[i] = splittedText[i].trim();

				while (splittedText.length < weekFile.songs.length)
					weekFile.songs.pop();

				for (i in 0...splittedText.length)
				{
					if (i >= weekFile.songs.length)
						weekFile.songs.push([splittedText[i], 'face', [146, 113, 253]]);
					else
					{
						weekFile.songs[i][0] = splittedText[i];
						if (weekFile.songs[i][1] == null || Std.string(weekFile.songs[i][1]).trim().length == 0)
							weekFile.songs[i][1] = 'face';
						if (weekFile.songs[i][2] == null)
							weekFile.songs[i][2] = [146, 113, 253];
					}
				}
				updateText();
				unsavedProgress = true;
			}
			else if (sender == weekBeforeInputText)
			{
				weekFile.weekBefore = weekBeforeInputText.text.trim();
				unsavedProgress = true;
			}
			else if (sender == difficultiesInputText)
			{
				weekFile.difficulties = difficultiesInputText.text.trim();
				unsavedProgress = true;
			}
			else if (sender == mcFileInput)
			{
				curMenuCharName = mcFileInput.text.trim();
				updateMenuCharOffsetDisplay();
			}
			else if (sender == mcImageInput && menuCharFile != null)
			{
				menuCharFile.image = mcImageInput.text.trim();
				menuCharUnsaved = true;
			}
			else if (sender == mcIdleInput && menuCharFile != null)
			{
				menuCharFile.idle_anim = mcIdleInput.text;
				menuCharUnsaved = true;
			}
			else if (sender == mcConfirmInput && menuCharFile != null)
			{
				menuCharFile.confirm_anim = mcConfirmInput.text;
				menuCharUnsaved = true;
			}
		}
		else if (id == PsychUINumericStepper.CHANGE_EVENT && (sender is PsychUINumericStepper))
		{
			if (_updatingMenuCharUI || menuCharFile == null) return;
			if (sender == mcScaleStepper)
			{
				menuCharFile.scale = mcScaleStepper.value;
				var ch = grpWeekCharacters.members[curCharSlot];
				if (ch != null)
				{
					ch.scale.set(menuCharFile.scale, menuCharFile.scale);
					ch.updateHitbox();
					ch.offset.set(menuCharFile.position[0], menuCharFile.position[1]);
				}
				menuCharUnsaved = true;
			}
			else if (sender == mcOffXStepper || sender == mcOffYStepper)
			{
				applyMenuCharOffset(Math.round(mcOffXStepper.value), Math.round(mcOffYStepper.value), true);
			}
		}
	}

	function isMouseOverUI():Bool
	{
		if (UI_box == null || !UI_box.visible) return false;
		var mx:Float = FlxG.mouse.screenX;
		var my:Float = FlxG.mouse.screenY;
		var w:Float = UI_box.bg != null ? UI_box.bg.width : UI_box.width;
		var h:Float = UI_box.isMinimized ? 20 : (UI_box.bg != null ? UI_box.bg.height : UI_box.height);
		if (mx >= UI_box.x && mx <= UI_box.x + w && my >= UI_box.y && my <= UI_box.y + h) return true;
		return my >= 640;
	}

	override function update(elapsed:Float)
	{
		if (loadedWeek != null)
		{
			weekFile = loadedWeek;
			loadedWeek = null;
			reloadAllShit();
			loadMenuCharForSlot(curCharSlot, UI_box.selectedName == 'Menu Char');
			showStatus('Loaded week: $weekFileName', FlxColor.LIME);
		}

		if (statusTimer > 0)
		{
			statusTimer -= elapsed;
			if (statusTimer <= 0) statusTxt.text = '';
			else if (statusTimer < 0.5) statusTxt.alpha = statusTimer / 0.5;
		}

		var dx:Float = FlxG.mouse.screenX - _prevMouseX;
		var dy:Float = FlxG.mouse.screenY - _prevMouseY;

		if (UI_box.selectedName != _lastTab)
			onTabChanged(UI_box.selectedName);

		if (PsychUIInputText.focusOn == null)
		{
			ClientPrefs.toggleVolumeKeys(true);
			var inMenuChar:Bool = (UI_box.selectedName == 'Menu Char');
			var overUI:Bool = isMouseOverUI();

			if (FlxG.keys.justPressed.ESCAPE)
			{
				if (!unsavedProgress && !menuCharUnsaved)
				{
					MusicBeatState.switchState(new MasterEditorMenu());
					FlxG.sound.playMusic(Paths.music('freakyMenu'));
				}
				else openSubState(new ExitConfirmationPrompt(function()
				{
					unsavedProgress = false;
					menuCharUnsaved = false;
				}));
				return;
			}

			if (FlxG.keys.pressed.CONTROL && FlxG.keys.justPressed.S)
			{
				if (inMenuChar)
				{
					if (FlxG.keys.pressed.SHIFT) saveMenuCharAs();
					else quickSaveMenuChar();
				}
				else
				{
					if (FlxG.keys.pressed.SHIFT) saveWeek(weekFile);
					else
					{
						var savedPath = quickSaveWeek(weekFile);
						if (savedPath != null) showStatus('Quick Saved: $savedPath', FlxColor.LIME);
					}
				}
			}

			if (!overUI && !_ignoreMouseThisFrame && FlxG.mouse.justPressed && FlxG.mouse.screenY >= 56 && FlxG.mouse.screenY <= 442)
			{
				var mx:Float = FlxG.mouse.screenX;
				var slotClicked:Int = (mx < FlxG.width * 0.36) ? 0 : (mx < FlxG.width * 0.64 ? 1 : 2);
				openSlotInMenuChar(slotClicked);
			}

			if (inMenuChar && menuCharFile != null)
			{
				if (FlxG.keys.justPressed.ONE) loadMenuCharForSlot(0, true);
				else if (FlxG.keys.justPressed.TWO) loadMenuCharForSlot(1, true);
				else if (FlxG.keys.justPressed.THREE) loadMenuCharForSlot(2, true);

				if (FlxG.keys.justPressed.SPACE)
				{
					var ch:MenuCharacter = grpWeekCharacters.members[curCharSlot];
					if (ch != null && ch.animation.exists('confirm'))
						ch.animation.play('confirm', true);
					else if (ch != null && ch.animation.exists('idle'))
						ch.animation.play('idle', true);
				}

				if (FlxG.keys.pressed.CONTROL)
				{
					if (FlxG.keys.justPressed.R)
					{
						pushCharUndo(curCharSlot, Math.round(menuCharFile.position[0]), Math.round(menuCharFile.position[1]), 0, 0);
						applyMenuCharOffset(0, 0, true);
						showStatus('Reset offset to [0, 0]');
					}
					else if (FlxG.keys.justPressed.Z)
					{
						if (FlxG.keys.pressed.SHIFT) redoCharOffset();
						else undoCharOffset();
					}
					else if (FlxG.keys.justPressed.Y)
					{
						redoCharOffset();
					}
				}

				var shiftMult:Int = FlxG.keys.pressed.SHIFT ? 10 : 1;
				var moveKeysP = [FlxG.keys.justPressed.LEFT, FlxG.keys.justPressed.RIGHT, FlxG.keys.justPressed.UP, FlxG.keys.justPressed.DOWN];
				var moveKeys = [FlxG.keys.pressed.LEFT, FlxG.keys.pressed.RIGHT, FlxG.keys.pressed.UP, FlxG.keys.pressed.DOWN];
				var addX:Int = 0;
				var addY:Int = 0;

				if (moveKeysP.contains(true))
				{
					if (!_arrowDragging)
					{
						_arrowDragging = true;
						_arrowStartX = Math.round(menuCharFile.position[0]);
						_arrowStartY = Math.round(menuCharFile.position[1]);
					}
					addX += ((moveKeysP[0] ? 1 : 0) - (moveKeysP[1] ? 1 : 0)) * shiftMult;
					addY += ((moveKeysP[2] ? 1 : 0) - (moveKeysP[3] ? 1 : 0)) * shiftMult;
				}

				if (moveKeys.contains(true))
				{
					_holdingArrowsTime += elapsed;
					if (_holdingArrowsTime > 0.45)
					{
						_holdingArrowsElapsed += elapsed;
						while (_holdingArrowsElapsed > (1 / 60))
						{
							addX += ((moveKeys[0] ? 1 : 0) - (moveKeys[1] ? 1 : 0)) * shiftMult;
							addY += ((moveKeys[2] ? 1 : 0) - (moveKeys[3] ? 1 : 0)) * shiftMult;
							_holdingArrowsElapsed -= (1 / 60);
						}
					}
				}
				else
				{
					_holdingArrowsTime = 0;
					_holdingArrowsElapsed = 0;
					flushCharArrowUndo();
				}

				if (addX != 0 || addY != 0)
					applyMenuCharOffset(Math.round(menuCharFile.position[0]) + addX, Math.round(menuCharFile.position[1]) + addY, true);

				if (!overUI && FlxG.mouse.justPressedRight)
				{
					_isDraggingOffset = true;
					_dragAccX = menuCharFile.position[0];
					_dragAccY = menuCharFile.position[1];
					_dragStartX = Math.round(menuCharFile.position[0]);
					_dragStartY = Math.round(menuCharFile.position[1]);
				}
				if (_isDraggingOffset)
				{
					if (FlxG.mouse.pressedRight)
					{
						if (dx != 0 || dy != 0)
						{
							var mult:Float = FlxG.keys.pressed.SHIFT ? 2.0 : 1.0;
							_dragAccX -= dx * mult;
							_dragAccY -= dy * mult;
							var rx:Int = Math.round(_dragAccX);
							var ry:Int = Math.round(_dragAccY);
							if (rx != Math.round(menuCharFile.position[0]) || ry != Math.round(menuCharFile.position[1]))
								applyMenuCharOffset(rx, ry, true);
						}
					}
					else
					{
						_isDraggingOffset = false;
						pushCharUndo(curCharSlot, _dragStartX, _dragStartY, Math.round(menuCharFile.position[0]), Math.round(menuCharFile.position[1]));
					}
				}
			}
		}
		else ClientPrefs.toggleVolumeKeys(false);

		for (ch in grpWeekCharacters.members)
		{
			if (ch != null && ch.animation.curAnim != null && ch.animation.curAnim.name == 'confirm' && ch.animation.curAnim.finished && ch.animation.exists('idle'))
				ch.animation.play('idle', true);
		}

		super.update(elapsed);

		lock.y = weekThing.y;
		missingFileText.y = weekThing.y + 36;
		_prevMouseX = FlxG.mouse.screenX;
		_prevMouseY = FlxG.mouse.screenY;
		_ignoreMouseThisFrame = false;
	}

	function recalculateStuffPosition()
	{
		weekThing.screenCenter(X);
		lock.x = weekThing.width + 10 + weekThing.x;
	}

	var _charFile:FileReference = null;
	var _charFileMode:Int = 0;

	function cleanupCharFileRef():Void
	{
		if (_charFile == null) return;
		if (_charFileMode == 1)
		{
			_charFile.removeEventListener(#if desktop Event.SELECT #else Event.COMPLETE #end, onCharLoadComplete);
			_charFile.removeEventListener(Event.CANCEL, onCharFileCancel);
			_charFile.removeEventListener(IOErrorEvent.IO_ERROR, onCharFileError);
		}
		else if (_charFileMode == 2)
		{
			_charFile.removeEventListener(#if desktop Event.SELECT #else Event.COMPLETE #end, onCharSaveComplete);
			_charFile.removeEventListener(Event.CANCEL, onCharFileCancel);
			_charFile.removeEventListener(IOErrorEvent.IO_ERROR, onCharFileError);
		}
		_charFile = null;
		_charFileMode = 0;
	}

	function resolveMenuCharSaveName():String
	{
		if (curMenuCharName != null && curMenuCharName.trim().length > 0)
			return curMenuCharName.trim();
		var splitted:Array<String> = mcImageInput.text.trim().split('_');
		return splitted[splitted.length - 1].toLowerCase().replace(' ', '');
	}

	function loadMenuCharFile():Void
	{
		if (_charFile != null) return;
		var jsonFilter:FileFilter = new FileFilter('JSON', 'json');
		_charFileMode = 1;
		_charFile = new FileReference();
		_charFile.addEventListener(#if desktop Event.SELECT #else Event.COMPLETE #end, onCharLoadComplete);
		_charFile.addEventListener(Event.CANCEL, onCharFileCancel);
		_charFile.addEventListener(IOErrorEvent.IO_ERROR, onCharFileError);
		_charFile.browse([#if !mac jsonFilter #end]);
	}

	function onCharLoadComplete(_):Void
	{
		if (_charFile == null) return;
		#if sys
		var fullPath:String = null;
		var fileName:String = _charFile.name;
		@:privateAccess
		if (_charFile.__path != null) fullPath = _charFile.__path;
		cleanupCharFileRef();

		if (fullPath != null)
		{
			var rawJson:String = File.getContent(fullPath);
			if (rawJson != null)
			{
				var loadedChar:MenuCharacterFile = cast Json.parse(rawJson);
				if (loadedChar != null && loadedChar.idle_anim != null && loadedChar.confirm_anim != null)
				{
					if (loadedChar.position == null || loadedChar.position.length < 2) loadedChar.position = [0, 0];
					var cutName:String = fileName.substr(0, fileName.length - 5);
					menuCharFile = loadedChar;
					curMenuCharName = cutName;
					menuCharUnsaved = false;
					syncSlotNameToWeek(cutName);
					syncMenuCharUI();
					reloadSelectedMenuChar();
					showStatus('Loaded char: $cutName', FlxColor.LIME);
					return;
				}
			}
		}
		showStatus('Invalid menu character JSON!', FlxColor.RED);
		#else
		cleanupCharFileRef();
		#end
	}

	function quickSaveMenuChar():Void
	{
		if (menuCharFile == null) return;
		#if sys
		var name:String = resolveMenuCharSaveName();
		var data:String = PsychJsonPrinter.print(menuCharFile, ['position']);
		if (name.length == 0 || data.length == 0) return;

		var savePath:String = null;
		var rel:String = 'images/menucharacters/$name.json';
		#if MODS_ALLOWED
		var modPath:String = Paths.modFolders(rel);
		if (FileSystem.exists(modPath)) savePath = modPath;
		#end
		if (savePath == null)
		{
			var found:String = Paths.getPath(rel, TEXT, null, true);
			if (found != null && FileSystem.exists(found)) savePath = found;
		}

		if (savePath != null)
		{
			try
			{
				File.saveContent(savePath, data);
				menuCharUnsaved = false;
				syncSlotNameToWeek(name);
				if (menuCharDropDown != null) menuCharDropDown.list = scanJsonList('images/menucharacters/');
				showStatus('Quick Saved Char: $savePath', FlxColor.LIME);
				FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
				return;
			}
			catch (e:Dynamic)
			{
				showStatus('Save failed: $e', FlxColor.RED);
			}
		}
		#end
		saveMenuCharAs();
	}

	function saveMenuCharAs():Void
	{
		if (_charFile != null || menuCharFile == null) return;
		var data:String = PsychJsonPrinter.print(menuCharFile, ['position']);
		if (data.length > 0)
		{
			var charName:String = resolveMenuCharSaveName();
			_charFileMode = 2;
			_charFile = new FileReference();
			_charFile.addEventListener(#if desktop Event.SELECT #else Event.COMPLETE #end, onCharSaveComplete);
			_charFile.addEventListener(Event.CANCEL, onCharFileCancel);
			_charFile.addEventListener(IOErrorEvent.IO_ERROR, onCharFileError);
			_charFile.save(data, charName + ".json");
		}
	}

	function onCharSaveComplete(_):Void
	{
		cleanupCharFileRef();
		menuCharUnsaved = false;
		if (menuCharDropDown != null) menuCharDropDown.list = scanJsonList('images/menucharacters/');
		showStatus('Saved char: ${resolveMenuCharSaveName()}.json', FlxColor.LIME);
	}

	function onCharFileCancel(_):Void
	{
		cleanupCharFileRef();
	}

	function onCharFileError(_):Void
	{
		cleanupCharFileRef();
		showStatus('File operation failed!', FlxColor.RED);
	}

	private static var _file:FileReference;
	public static function loadWeek()
	{
		if (_file != null) return;
		var jsonFilter:FileFilter = new FileFilter('JSON', 'json');
		_file = new FileReference();
		_file.addEventListener(#if desktop Event.SELECT #else Event.COMPLETE #end, onLoadComplete);
		_file.addEventListener(Event.CANCEL, onLoadCancel);
		_file.addEventListener(IOErrorEvent.IO_ERROR, onLoadError);
		_file.browse([#if !mac jsonFilter #end]);
	}

	public static var loadedWeek:WeekFile = null;
	public static var loadError:Bool = false;
	private static function onLoadComplete(_):Void
	{
		_file.removeEventListener(#if desktop Event.SELECT #else Event.COMPLETE #end, onLoadComplete);
		_file.removeEventListener(Event.CANCEL, onLoadCancel);
		_file.removeEventListener(IOErrorEvent.IO_ERROR, onLoadError);

		#if sys
		var fullPath:String = null;
		@:privateAccess
		if (_file.__path != null) fullPath = _file.__path;

		if (fullPath != null)
		{
			var rawJson:String = File.getContent(fullPath);
			if (rawJson != null)
			{
				loadedWeek = cast Json.parse(rawJson);
				if (loadedWeek.weekCharacters != null && loadedWeek.weekName != null)
				{
					var cutName:String = _file.name.substr(0, _file.name.length - 5);
					loadError = false;
					weekFileName = cutName;
					_file = null;
					unsavedProgress = false;
					return;
				}
			}
		}
		loadError = true;
		loadedWeek = null;
		_file = null;
		#else
		_file = null;
		#end
	}

	private static function onLoadCancel(_):Void
	{
		_file.removeEventListener(#if desktop Event.SELECT #else Event.COMPLETE #end, onLoadComplete);
		_file.removeEventListener(Event.CANCEL, onLoadCancel);
		_file.removeEventListener(IOErrorEvent.IO_ERROR, onLoadError);
		_file = null;
	}

	private static function onLoadError(_):Void
	{
		_file.removeEventListener(#if desktop Event.SELECT #else Event.COMPLETE #end, onLoadComplete);
		_file.removeEventListener(Event.CANCEL, onLoadCancel);
		_file.removeEventListener(IOErrorEvent.IO_ERROR, onLoadError);
		_file = null;
	}

	public static function quickSaveWeek(weekFile:WeekFile):String
	{
		#if sys
		var data:String = haxe.Json.stringify(weekFile, "\t");
		if (data.length == 0) return null;

		var savePath:String = null;
		var rel:String = 'weeks/$weekFileName.json';
		#if MODS_ALLOWED
		var modPath:String = Paths.modFolders(rel);
		if (FileSystem.exists(modPath)) savePath = modPath;
		#end
		if (savePath == null)
		{
			var found:String = Paths.getPath(rel, TEXT, null, true);
			if (found != null && FileSystem.exists(found)) savePath = found;
		}

		if (savePath != null)
		{
			try
			{
				File.saveContent(savePath, data);
				unsavedProgress = false;
				FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
				return savePath;
			}
			catch (e:Dynamic) {}
		}
		#end
		saveWeek(weekFile);
		return null;
	}

	public static function saveWeek(weekFile:WeekFile)
	{
		if (_file != null) return;
		var data:String = haxe.Json.stringify(weekFile, "\t");
		if (data.length > 0)
		{
			_file = new FileReference();
			_file.addEventListener(#if desktop Event.SELECT #else Event.COMPLETE #end, onSaveComplete);
			_file.addEventListener(Event.CANCEL, onSaveCancel);
			_file.addEventListener(IOErrorEvent.IO_ERROR, onSaveError);
			_file.save(data, weekFileName + ".json");
		}
	}

	private static function onSaveComplete(_):Void
	{
		_file.removeEventListener(#if desktop Event.SELECT #else Event.COMPLETE #end, onSaveComplete);
		_file.removeEventListener(Event.CANCEL, onSaveCancel);
		_file.removeEventListener(IOErrorEvent.IO_ERROR, onSaveError);
		_file = null;
		unsavedProgress = false;
	}

	private static function onSaveCancel(_):Void
	{
		_file.removeEventListener(#if desktop Event.SELECT #else Event.COMPLETE #end, onSaveComplete);
		_file.removeEventListener(Event.CANCEL, onSaveCancel);
		_file.removeEventListener(IOErrorEvent.IO_ERROR, onSaveError);
		_file = null;
	}

	private static function onSaveError(_):Void
	{
		_file.removeEventListener(#if desktop Event.SELECT #else Event.COMPLETE #end, onSaveComplete);
		_file.removeEventListener(Event.CANCEL, onSaveCancel);
		_file.removeEventListener(IOErrorEvent.IO_ERROR, onSaveError);
		_file = null;
	}
}

class WeekEditorFreeplayState extends MusicBeatState implements PsychUIEventHandler.PsychUIEvent
{
	var weekFile:WeekFile = null;
	public function new(weekFile:WeekFile = null)
	{
		super();
		this.weekFile = WeekData.createWeekFile();
		if (weekFile != null) this.weekFile = weekFile;
	}

	var bg:FlxSprite;
	private var grpSongs:FlxTypedGroup<Alphabet>;
	private var iconArray:Array<HealthIcon> = [];
	var statusTxt:FlxText;
	var statusTimer:Float = 0;

	var curSelected:Int = 0;
	var _updatingUI:Bool = false;

	override function create()
	{
		bg = new FlxSprite().loadGraphic(Paths.image('menuDesat'));
		bg.antialiasing = ClientPrefs.data.antialiasing;
		bg.color = FlxColor.WHITE;
		add(bg);

		grpSongs = new FlxTypedGroup<Alphabet>();
		add(grpSongs);

		for (i in 0...weekFile.songs.length)
		{
			var songText:Alphabet = new Alphabet(90, 320, weekFile.songs[i][0], true);
			songText.isMenuItem = true;
			songText.targetY = i;
			grpSongs.add(songText);
			songText.scaleX = Math.min(1, 980 / songText.width);
			songText.snapToPosition();

			var icon:HealthIcon = new HealthIcon(weekFile.songs[i][1]);
			icon.sprTracker = songText;
			iconArray.push(icon);
			add(icon);
		}

		addEditorBox();

		statusTxt = new FlxText(16, FlxG.height - 80, 700, '', 16);
		statusTxt.setFormat(Paths.font("vcr.ttf"), 16, FlxColor.YELLOW, LEFT, OUTLINE_FAST, FlxColor.BLACK);
		statusTxt.borderSize = 1;
		statusTxt.scrollFactor.set();
		add(statusTxt);

		changeSelection(0, true);
		FlxG.mouse.visible = true;
		super.create();
	}

	override function destroy()
	{
		ClientPrefs.toggleVolumeKeys(true);
		super.destroy();
	}

	function showStatus(msg:String, color:FlxColor = FlxColor.YELLOW):Void
	{
		statusTxt.text = msg;
		statusTxt.color = color;
		statusTxt.alpha = 1;
		statusTimer = 2.5;
	}

	var UI_box:PsychUIBox;
	function addEditorBox()
	{
		UI_box = new PsychUIBox(FlxG.width - 350, FlxG.height - 295, 270, 225, ['Freeplay']);
		UI_box.scrollFactor.set();
		addFreeplayUI();
		add(UI_box);

		var blackBlack:FlxSprite = new FlxSprite(0, 670).makeGraphic(FlxG.width, 50, FlxColor.BLACK);
		blackBlack.alpha = 0.6;
		add(blackBlack);

		var loadWeekButton:PsychUIButton = new PsychUIButton(0, 685, "Load Week", function() WeekEditorState.loadWeek());
		loadWeekButton.screenCenter(X);
		loadWeekButton.x -= 120;
		add(loadWeekButton);

		var storyModeButton:PsychUIButton = new PsychUIButton(0, 685, "Story Mode", function() MusicBeatState.switchState(new WeekEditorState(weekFile)));
		storyModeButton.screenCenter(X);
		add(storyModeButton);

		var saveWeekButton:PsychUIButton = new PsychUIButton(0, 685, "Save Week", function() WeekEditorState.saveWeek(weekFile));
		saveWeekButton.screenCenter(X);
		saveWeekButton.x += 120;
		add(saveWeekButton);
	}

	public function UIEvent(id:String, sender:Dynamic)
	{
		if (_updatingUI) return;

		if (id == PsychUICheckBox.CLICK_EVENT)
			WeekEditorState.unsavedProgress = true;

		if (id == PsychUIInputText.CHANGE_EVENT && (sender is PsychUIInputText))
		{
			if (curSelected >= 0 && curSelected < weekFile.songs.length)
			{
				weekFile.songs[curSelected][1] = iconInputText.text;
				iconArray[curSelected].changeIcon(iconInputText.text);
				WeekEditorState.unsavedProgress = true;
			}
		}
		else if (id == PsychUINumericStepper.CHANGE_EVENT && (sender is PsychUINumericStepper))
		{
			if (sender == bgColorStepperR || sender == bgColorStepperG || sender == bgColorStepperB)
			{
				updateBG();
				WeekEditorState.unsavedProgress = true;
			}
		}
	}

	var bgColorStepperR:PsychUINumericStepper;
	var bgColorStepperG:PsychUINumericStepper;
	var bgColorStepperB:PsychUINumericStepper;
	var iconInputText:PsychUIInputText;
	function addFreeplayUI()
	{
		var tab_group = UI_box.getTab('Freeplay').menu;

		bgColorStepperR = new PsychUINumericStepper(10, 35, 20, 255, 0, 255, 0);
		bgColorStepperG = new PsychUINumericStepper(90, 35, 20, 255, 0, 255, 0);
		bgColorStepperB = new PsychUINumericStepper(170, 35, 20, 255, 0, 255, 0);

		var copyColor:PsychUIButton = new PsychUIButton(10, 65, "Copy Color", function()
		{
			Clipboard.text = bg.color.red + ',' + bg.color.green + ',' + bg.color.blue;
			showStatus('Copied RGB: ${Clipboard.text}');
		}, 115);

		var pasteColor:PsychUIButton = new PsychUIButton(135, 65, "Paste Color", function()
		{
			if (Clipboard.text != null)
			{
				var leColor:Array<Int> = [];
				for (part in Clipboard.text.trim().split(','))
				{
					var toPush:Null<Int> = Std.parseInt(part.trim());
					if (toPush != null)
					{
						if (toPush > 255) toPush = 255;
						else if (toPush < 0) toPush = -toPush;
						leColor.push(toPush);
					}
				}

				if (leColor.length > 2)
				{
					_updatingUI = true;
					bgColorStepperR.value = leColor[0];
					bgColorStepperG.value = leColor[1];
					bgColorStepperB.value = leColor[2];
					_updatingUI = false;
					updateBG();
					WeekEditorState.unsavedProgress = true;
					showStatus('Pasted RGB: ${leColor[0]}, ${leColor[1]}, ${leColor[2]}');
				}
			}
		}, 115);

		iconInputText = new PsychUIInputText(10, 115, 115, '', 8);

		var getIconColorBtn:PsychUIButton = new PsychUIButton(135, 113, "Get Icon Color", function()
		{
			if (curSelected < 0 || curSelected >= iconArray.length) return;
			var col:FlxColor = FlxColor.fromInt(CoolUtil.dominantColor(iconArray[curSelected]));
			_updatingUI = true;
			bgColorStepperR.value = col.red;
			bgColorStepperG.value = col.green;
			bgColorStepperB.value = col.blue;
			_updatingUI = false;
			updateBG();
			WeekEditorState.unsavedProgress = true;
		}, 115);

		var hideFreeplayCheckbox:PsychUICheckBox = new PsychUICheckBox(10, 150, "Hide Week from Freeplay?", 150);
		hideFreeplayCheckbox.checked = weekFile.hideFreeplay;
		hideFreeplayCheckbox.onClick = function()
		{
			weekFile.hideFreeplay = hideFreeplayCheckbox.checked;
			WeekEditorState.unsavedProgress = true;
		};

		var hint:FlxText = new FlxText(10, 178, 250, 'Wheel/Click: Song | Ctrl+S: Quick Save');
		hint.alpha = 0.7;

		tab_group.add(new FlxText(10, 17, 0, 'Background Color R/G/B:'));
		tab_group.add(new FlxText(10, 97, 0, 'Selected Icon:'));
		tab_group.add(bgColorStepperR);
		tab_group.add(bgColorStepperG);
		tab_group.add(bgColorStepperB);
		tab_group.add(copyColor);
		tab_group.add(pasteColor);
		tab_group.add(iconInputText);
		tab_group.add(getIconColorBtn);
		tab_group.add(hideFreeplayCheckbox);
		tab_group.add(hint);
	}

	function updateBG()
	{
		if (curSelected < 0 || curSelected >= weekFile.songs.length) return;
		weekFile.songs[curSelected][2][0] = Math.round(bgColorStepperR.value);
		weekFile.songs[curSelected][2][1] = Math.round(bgColorStepperG.value);
		weekFile.songs[curSelected][2][2] = Math.round(bgColorStepperB.value);
		bg.color = FlxColor.fromRGB(weekFile.songs[curSelected][2][0], weekFile.songs[curSelected][2][1], weekFile.songs[curSelected][2][2]);
	}

	function changeSelection(change:Int = 0, silent:Bool = false)
	{
		if (weekFile.songs == null || weekFile.songs.length == 0) return;
		if (!silent) FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);

		curSelected = FlxMath.wrap(curSelected + change, 0, weekFile.songs.length - 1);
		for (num => item in grpSongs.members)
		{
			var icon:HealthIcon = iconArray[num];
			item.targetY = num - curSelected;
			item.alpha = (item.targetY == 0) ? 1 : 0.6;
			icon.alpha = item.alpha;
		}

		_updatingUI = true;
		iconInputText.text = weekFile.songs[curSelected][1];
		var colors = weekFile.songs[curSelected][2];
		bgColorStepperR.value = Math.round(colors[0]);
		bgColorStepperG.value = Math.round(colors[1]);
		bgColorStepperB.value = Math.round(colors[2]);
		_updatingUI = false;
		updateBG();
	}

	function isMouseOverUI():Bool
	{
		var mx:Float = FlxG.mouse.screenX;
		var my:Float = FlxG.mouse.screenY;
		if (my >= 670) return true;
		var w:Float = UI_box.bg != null ? UI_box.bg.width : UI_box.width;
		var h:Float = UI_box.isMinimized ? 20 : (UI_box.bg != null ? UI_box.bg.height : UI_box.height);
		return mx >= UI_box.x && mx <= UI_box.x + w && my >= UI_box.y && my <= UI_box.y + h;
	}

	override function update(elapsed:Float)
	{
		if (WeekEditorState.loadedWeek != null)
		{
			super.update(elapsed);
			FlxTransitionableState.skipNextTransIn = true;
			FlxTransitionableState.skipNextTransOut = true;
			MusicBeatState.switchState(new WeekEditorFreeplayState(WeekEditorState.loadedWeek));
			WeekEditorState.loadedWeek = null;
			return;
		}

		if (statusTimer > 0)
		{
			statusTimer -= elapsed;
			if (statusTimer <= 0) statusTxt.text = '';
			else if (statusTimer < 0.5) statusTxt.alpha = statusTimer / 0.5;
		}

		if (PsychUIInputText.focusOn != null)
			ClientPrefs.toggleVolumeKeys(false);
		else
		{
			ClientPrefs.toggleVolumeKeys(true);
			if (FlxG.keys.justPressed.ESCAPE)
			{
				if (!WeekEditorState.unsavedProgress)
				{
					MusicBeatState.switchState(new MasterEditorMenu());
					FlxG.sound.playMusic(Paths.music('freakyMenu'));
				}
				else openSubState(new ExitConfirmationPrompt(function() WeekEditorState.unsavedProgress = false));
				return;
			}

			if (FlxG.keys.pressed.CONTROL && FlxG.keys.justPressed.S)
			{
				if (FlxG.keys.pressed.SHIFT) WeekEditorState.saveWeek(weekFile);
				else
				{
					var saved = WeekEditorState.quickSaveWeek(weekFile);
					if (saved != null) showStatus('Quick Saved: $saved', FlxColor.LIME);
				}
			}

			if (controls.UI_UP_P) changeSelection(-1);
			if (controls.UI_DOWN_P) changeSelection(1);

			if (!isMouseOverUI())
			{
				if (FlxG.mouse.wheel != 0)
					changeSelection(FlxG.mouse.wheel > 0 ? -1 : 1);

				if (FlxG.mouse.justPressed)
				{
					var mx:Float = FlxG.mouse.screenX;
					var my:Float = FlxG.mouse.screenY;
					for (num => item in grpSongs.members)
					{
						if (mx >= item.x && mx <= item.x + Math.max(item.width, 200) && my >= item.y && my <= item.y + Math.max(item.height, 60))
						{
							if (num != curSelected) changeSelection(num - curSelected);
							break;
						}
					}
				}
			}
		}
		super.update(elapsed);
	}
}