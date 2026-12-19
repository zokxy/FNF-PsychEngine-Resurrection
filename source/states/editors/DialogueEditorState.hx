package states.editors;

import openfl.net.FileReference;
import openfl.events.Event;
import openfl.events.IOErrorEvent;
import flash.net.FileFilter;
import haxe.Json;

import objects.TypedAlphabet;

import cutscenes.DialogueBoxPsych;
import cutscenes.DialogueCharacter;
import states.editors.content.Prompt;
import states.editors.content.PsychJsonPrinter;

typedef DialoguePortraitUndo = {
	var type:Int;
	var anim:String;
	var oldX:Int;
	var oldY:Int;
	var newX:Int;
	var newY:Int;
}

class DialogueEditorState extends MusicBeatState implements PsychUIEventHandler.PsychUIEvent
{
	static inline var UNDO_POS:Int = 0;
	static inline var UNDO_LOOP:Int = 1;
	static inline var UNDO_IDLE:Int = 2;

	private static var DEFAULT_TEXT:String = "coolswag";
	private static var DEFAULT_BUBBLETYPE:String = "normal";

	var camGame:FlxCamera;
	var camHUD:FlxCamera;

	var mainGroup:FlxSpriteGroup;
	var hudGroup:FlxSpriteGroup;

	var character:DialogueCharacter;
	var ghostLoop:DialogueCharacter;
	var ghostIdle:DialogueCharacter;
	var box:FlxSprite;
	var daText:TypedAlphabet;

	var headerText:FlxText;
	var animText:FlxText;
	var offsetLoopText:FlxText;
	var offsetIdleText:FlxText;
	var zoomText:FlxText;
	var tipText:FlxText;
	var statusTxt:FlxText;
	var statusTimer:Float = 0;

	var defaultLine:DialogueLine;
	var dialogueFile:DialogueFile = null;
	var curSelected:Int = 0;
	var curAnim:Int = 0;
	var curPortraitName:String = DialogueCharacter.DEFAULT_CHARACTER;
	var curSelectedAnim:String = '';

	var dialogueUnsaved:Bool = false;
	var portraitUnsaved:Bool = false;
	var _loadedDialoguePath:String = null;
	var _loadedPortraitPath:String = null;
	var _startOnPortrait:Bool = false;
	var _lastTab:String = 'Dialogue';
	var _updatingUI:Bool = false;
	var _ignoreMouseThisFrame:Bool = false;
	var currentGhosts:Int = 0;
	var transitioning:Bool = false;

	var _uiMouse:FlxPoint = FlxPoint.get();
	var _prevUiX:Float = 0;
	var _prevUiY:Float = 0;
	var _isPanning:Bool = false;
	var _dragMode:Int = -1;
	var _dragAccX:Float = 0;
	var _dragAccY:Float = 0;
	var _dragStartX:Int = 0;
	var _dragStartY:Int = 0;
	var _dragAnim:String = '';

	var _holdTimeA:Float = 0;
	var _holdElapsedA:Float = 0;
	var _holdTimeB:Float = 0;
	var _holdElapsedB:Float = 0;
	var _keyDraggingType:Int = -1;
	var _keyStartX:Int = 0;
	var _keyStartY:Int = 0;
	var _keyAnim:String = '';

	var undoStack:Array<DialoguePortraitUndo> = [];
	var redoStack:Array<DialoguePortraitUndo> = [];

	public function new(startOnPortrait:Bool = false)
	{
		super();
		this._startOnPortrait = startOnPortrait;
	}

	override function create()
	{
		persistentUpdate = persistentDraw = true;
		camGame = initPsychCamera();
		camGame.bgColor = FlxColor.fromHSL(0, 0, 0.5);
		camHUD = new FlxCamera();
		camHUD.bgColor.alpha = 0;
		FlxG.cameras.add(camHUD, false);

		defaultLine = {
			portrait: DialogueCharacter.DEFAULT_CHARACTER,
			expression: 'talk',
			text: DEFAULT_TEXT,
			boxState: DEFAULT_BUBBLETYPE,
			speed: 0.05,
			sound: ''
		};

		dialogueFile = {
			dialogue: [copyDefaultLine()]
		};

		mainGroup = new FlxSpriteGroup();
		mainGroup.cameras = [camGame];
		hudGroup = new FlxSpriteGroup();
		hudGroup.cameras = [camGame];
		add(mainGroup);
		add(hudGroup);

		character = new DialogueCharacter();
		character.scrollFactor.set();
		mainGroup.add(character);

		ghostLoop = new DialogueCharacter();
		ghostLoop.alpha = 0;
		ghostLoop.color = FlxColor.RED;
		ghostLoop.isGhost = true;
		ghostLoop.jsonFile = character.jsonFile;
		ghostLoop.cameras = [camGame];
		mainGroup.add(ghostLoop);

		ghostIdle = new DialogueCharacter();
		ghostIdle.alpha = 0;
		ghostIdle.color = FlxColor.BLUE;
		ghostIdle.isGhost = true;
		ghostIdle.jsonFile = character.jsonFile;
		ghostIdle.cameras = [camGame];
		mainGroup.add(ghostIdle);

		box = new FlxSprite(70, 370);
		box.antialiasing = ClientPrefs.data.antialiasing;
		box.frames = Paths.getSparrowAtlas('speech_bubble');
		box.scrollFactor.set();
		box.animation.addByPrefix('normal', 'speech bubble normal', 24);
		box.animation.addByPrefix('angry', 'AHH speech bubble', 24);
		box.animation.addByPrefix('center', 'speech bubble middle', 24);
		box.animation.addByPrefix('center-angry', 'AHH Speech Bubble middle', 24);
		box.animation.play('normal', true);
		box.setGraphicSize(Std.int(box.width * 0.9));
		box.updateHitbox();
		hudGroup.add(box);

		daText = new TypedAlphabet(DialogueBoxPsych.DEFAULT_TEXT_X, DialogueBoxPsych.DEFAULT_TEXT_Y, '', 0.05, false);
		daText.setScale(0.7);
		daText.text = DEFAULT_TEXT;
		hudGroup.add(daText);

		headerText = new FlxText(12, 10, 700, '', 22);
		headerText.setFormat(Paths.font("vcr.ttf"), 22, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		headerText.borderSize = 1;
		headerText.scrollFactor.set();
		headerText.cameras = [camHUD];
		add(headerText);

		animText = new FlxText(12, 38, 700, '', 18);
		animText.setFormat(Paths.font("vcr.ttf"), 18, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		animText.borderSize = 1;
		animText.scrollFactor.set();
		animText.cameras = [camHUD];
		add(animText);

		offsetLoopText = new FlxText(12, 10, 500, '', 26);
		offsetLoopText.setFormat(Paths.font("vcr.ttf"), 26, 0xFFFF6666, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		offsetLoopText.borderSize = 1;
		offsetLoopText.scrollFactor.set();
		offsetLoopText.cameras = [camHUD];
		offsetLoopText.visible = false;
		add(offsetLoopText);

		offsetIdleText = new FlxText(12, 42, 500, '', 26);
		offsetIdleText.setFormat(Paths.font("vcr.ttf"), 26, 0xFF66B2FF, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		offsetIdleText.borderSize = 1;
		offsetIdleText.scrollFactor.set();
		offsetIdleText.cameras = [camHUD];
		offsetIdleText.visible = false;
		add(offsetIdleText);

		zoomText = new FlxText(12, 74, 240, 'Zoom: 1x', 16);
		zoomText.setFormat(Paths.font("vcr.ttf"), 16, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		zoomText.borderSize = 1;
		zoomText.scrollFactor.set();
		zoomText.cameras = [camHUD];
		zoomText.visible = false;
		add(zoomText);

		tipText = new FlxText(12, FlxG.height - 26, FlxG.width - 24, '', 14);
		tipText.setFormat(Paths.font("vcr.ttf"), 14, FlxColor.WHITE, RIGHT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		tipText.borderSize = 1;
		tipText.scrollFactor.set();
		tipText.cameras = [camHUD];
		add(tipText);

		statusTxt = new FlxText(12, FlxG.height - 28, 600, '', 16);
		statusTxt.setFormat(Paths.font("vcr.ttf"), 16, FlxColor.YELLOW, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		statusTxt.borderSize = 1;
		statusTxt.scrollFactor.set();
		statusTxt.cameras = [camHUD];
		add(statusTxt);

		addEditorBox();
		FlxG.mouse.visible = true;

		changeText(0);
		if (_startOnPortrait)
		{
			UI_box.selectedName = 'Portrait';
			onTabChanged('Portrait');
		}
		else
		{
			updateTipText();
		}

		FlxG.mouse.getScreenPosition(camHUD, _uiMouse);
		_prevUiX = _uiMouse.x;
		_prevUiY = _uiMouse.y;

		super.create();
	}

	override function destroy()
	{
		ClientPrefs.toggleVolumeKeys(true);
		cleanupFileRef();
		_uiMouse.put();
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

	function scanDialoguePortraits():Array<String>
	{
		var list:Array<String> = [];
		#if sys
		for (dir in Mods.directoriesWithFile(Paths.getSharedPath(), 'images/dialogue/'))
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
		if (list.length < 1) list.push(DialogueCharacter.DEFAULT_CHARACTER);
		return list;
	}

	var UI_box:PsychUIBox;
	function addEditorBox()
	{
		UI_box = new PsychUIBox(FlxG.width - 335, 14, 320, 310, ['Dialogue', 'Portrait', 'Portrait Anims']);
		UI_box.scrollFactor.set();
		UI_box.cameras = [camHUD];
		addDialogueLineUI();
		addPortraitUI();
		addPortraitAnimsUI();
		add(UI_box);
		UI_box.selectedName = 'Dialogue';
		_lastTab = 'Dialogue';
	}

	var lineCounterTxt:FlxText;
	var portraitDropDown:PsychUIDropDownMenu;
	var characterInputText:PsychUIInputText;
	var expressionDropDown:PsychUIDropDownMenu;
	var lineInputText:PsychUIInputText;
	var angryCheckbox:PsychUICheckBox;
	var speedStepper:PsychUINumericStepper;
	var soundInputText:PsychUIInputText;

	function addDialogueLineUI()
	{
		var tab_group = UI_box.getTab('Dialogue').menu;

		var prevBtn:PsychUIButton = new PsychUIButton(10, 10, '<', function() changeText(-1), 24);
		var nextBtn:PsychUIButton = new PsychUIButton(38, 10, '>', function() changeText(1), 24);
		lineCounterTxt = new FlxText(68, 13, 82, '1 / 1');

		var addBtn:PsychUIButton = new PsychUIButton(154, 10, '+', function() addNewDialogueLine(false), 26);
		addBtn.normalStyle.bgColor = FlxColor.GREEN;
		addBtn.normalStyle.textColor = FlxColor.WHITE;

		var dupBtn:PsychUIButton = new PsychUIButton(184, 10, 'Dup', function() addNewDialogueLine(true), 40);
		var delBtn:PsychUIButton = new PsychUIButton(228, 10, '-', removeCurrentDialogueLine, 26);
		delBtn.normalStyle.bgColor = FlxColor.RED;
		delBtn.normalStyle.textColor = FlxColor.WHITE;

		var editPortBtn:PsychUIButton = new PsychUIButton(258, 10, 'Edit', function()
		{
			UI_box.selectedName = 'Portrait';
			onTabChanged('Portrait');
		}, 50);

		portraitDropDown = new PsychUIDropDownMenu(10, 52, scanDialoguePortraits(), function(id:Int, name:String)
		{
			if (_updatingUI || name == null || name.length == 0) return;
			characterInputText.text = name;
			applyLinePortrait(name);
		}, 125);

		characterInputText = new PsychUIInputText(162, 52, 146, DialogueCharacter.DEFAULT_CHARACTER, 8);

		expressionDropDown = new PsychUIDropDownMenu(10, 94, [''], function(id:Int, expr:String)
		{
			if (_updatingUI || expr == null || expr.length == 0) return;
			dialogueFile.dialogue[curSelected].expression = expr;
			dialogueUnsaved = true;
			if (character.jsonFile.animations != null)
			{
				for (i => a in character.jsonFile.animations)
					if (a != null && a.anim == expr) { curAnim = i; break; }
			}
			if (character.dialogueAnimations.exists(expr))
				character.playAnim(expr, daText.finishedText);
			updateAnimText();
		}, 125);

		angryCheckbox = new PsychUICheckBox(162, 95, "Angry Textbox", 130, function()
		{
			updateTextBox();
			dialogueFile.dialogue[curSelected].boxState = (angryCheckbox.checked ? 'angry' : 'normal');
			dialogueUnsaved = true;
		});

		speedStepper = new PsychUINumericStepper(10, 136, 0.005, 0.05, 0, 0.5, 3, 95);
		soundInputText = new PsychUIInputText(122, 136, 186, '', 8);

		lineInputText = new PsychUIInputText(10, 178, 298, DEFAULT_TEXT, 8);
		lineInputText.onPressEnter = function(e)
		{
			if (e.shiftKey)
			{
				lineInputText.text += '\n';
				lineInputText.caretIndex++;
			}
			else PsychUIInputText.focusOn = null;
		};

		var replayBtn:PsychUIButton = new PsychUIButton(10, 212, 'Replay (Space)', function() reloadText(false), 144);
		var moveLBtn:PsychUIButton = new PsychUIButton(164, 212, 'Move <', function() swapDialogueLine(-1), 68);
		var moveRBtn:PsychUIButton = new PsychUIButton(240, 212, 'Move >', function() swapDialogueLine(1), 68);

		var loadBtn:PsychUIButton = new PsychUIButton(10, 244, "Load", loadDialogue, 92);
		var saveAsBtn:PsychUIButton = new PsychUIButton(112, 244, "Save As...", saveDialogue, 92);
		var quickBtn:PsychUIButton = new PsychUIButton(214, 244, "Quick Save", quickSaveDialogue, 94);
		quickBtn.normalStyle.bgColor = 0xFF2F855A;
		quickBtn.normalStyle.textColor = FlxColor.WHITE;

		tab_group.add(prevBtn);
		tab_group.add(nextBtn);
		tab_group.add(lineCounterTxt);
		tab_group.add(addBtn);
		tab_group.add(dupBtn);
		tab_group.add(delBtn);
		tab_group.add(editPortBtn);

		tab_group.add(new FlxText(10, 36, 120, 'Portrait Preset:'));
		tab_group.add(new FlxText(162, 36, 140, 'Portrait Name:'));
		tab_group.add(new FlxText(10, 78, 120, 'Expression:'));
		tab_group.add(new FlxText(10, 120, 100, 'Text Speed:'));
		tab_group.add(new FlxText(122, 120, 150, 'Sound file name:'));
		tab_group.add(new FlxText(10, 162, 200, 'Dialogue Text (Shift+Enter: Newline):'));

		tab_group.add(characterInputText);
		tab_group.add(angryCheckbox);
		tab_group.add(speedStepper);
		tab_group.add(soundInputText);
		tab_group.add(lineInputText);
		tab_group.add(replayBtn);
		tab_group.add(moveLBtn);
		tab_group.add(moveRBtn);
		tab_group.add(loadBtn);
		tab_group.add(saveAsBtn);
		tab_group.add(quickBtn);
		tab_group.add(expressionDropDown);
		tab_group.add(portraitDropDown);
	}

	var portPresetDropDown:PsychUIDropDownMenu;
	var portFileInput:PsychUIInputText;
	var imageInputText:PsychUIInputText;
	var posBtns:Array<PsychUIButton> = [];
	var xStepper:PsychUINumericStepper;
	var yStepper:PsychUINumericStepper;
	var scaleStepper:PsychUINumericStepper;
	var noAntialiasingCheckbox:PsychUICheckBox;

	function addPortraitUI()
	{
		var tab_group = UI_box.getTab('Portrait').menu;

		portPresetDropDown = new PsychUIDropDownMenu(10, 22, scanDialoguePortraits(), function(id:Int, name:String)
		{
			if (_updatingUI || name == null || name.length == 0) return;
			loadPortraitByName(name);
		}, 125);

		portFileInput = new PsychUIInputText(162, 22, 146, curPortraitName, 8);

		imageInputText = new PsychUIInputText(10, 64, 210, character.jsonFile.image, 8);
		var reloadBtn:PsychUIButton = new PsychUIButton(228, 62, 'Reload', function() reloadCharacter(true), 80);

		posBtns = [];
		var posNames:Array<String> = ['Left', 'Center', 'Right'];
		var posKeys:Array<String> = ['left', 'center', 'right'];
		for (i in 0...3)
		{
			var key:String = posKeys[i];
			var btn:PsychUIButton = new PsychUIButton(10 + i * 102, 104, posNames[i], function()
			{
				character.jsonFile.dialogue_pos = key;
				portraitUnsaved = true;
				updatePosButtons();
				reloadCharacter();
				updateTextBox();
			}, 94);
			posBtns.push(btn);
			tab_group.add(btn);
		}

		xStepper = new PsychUINumericStepper(10, 148, 10, character.jsonFile.position[0], -2000, 2000, 0, 88);
		yStepper = new PsychUINumericStepper(110, 148, 10, character.jsonFile.position[1], -2000, 2000, 0, 88);
		scaleStepper = new PsychUINumericStepper(212, 148, 0.05, character.jsonFile.scale, 0.1, 10, 2, 96);

		noAntialiasingCheckbox = new PsychUICheckBox(10, 184, "No Antialiasing", 130, function()
		{
			character.jsonFile.no_antialiasing = noAntialiasingCheckbox.checked;
			applyCharacterAntialiasing();
			portraitUnsaved = true;
		});

		var toggleBoxBtn:PsychUIButton = new PsychUIButton(162, 182, 'Toggle Bubble (H)', function()
		{
			hudGroup.visible = !hudGroup.visible;
		}, 146);

		var loadCharBtn:PsychUIButton = new PsychUIButton(10, 218, 'Load Char', loadPortraitDialog, 92);
		var saveCharAsBtn:PsychUIButton = new PsychUIButton(112, 218, 'Save As...', savePortraitDialog, 92);
		var quickCharBtn:PsychUIButton = new PsychUIButton(214, 218, 'Quick Save', quickSavePortrait, 94);
		quickCharBtn.normalStyle.bgColor = 0xFF2F855A;
		quickCharBtn.normalStyle.textColor = FlxColor.WHITE;

		var hint:FlxText = new FlxText(10, 250, 298, 'RMB Drag: Move Position | Wheel/MMB: Zoom/Pan\nCtrl+Z/Y: Undo | Ctrl+S: Quick Save Portrait');
		hint.alpha = 0.7;

		tab_group.add(new FlxText(10, 6, 120, 'Load Portrait:'));
		tab_group.add(new FlxText(162, 6, 140, 'Save File Name:'));
		tab_group.add(new FlxText(10, 48, 180, 'Image (images/dialogue/):'));
		tab_group.add(new FlxText(10, 88, 150, 'Portrait Alignment:'));
		tab_group.add(new FlxText(10, 132, 85, 'Pos X:'));
		tab_group.add(new FlxText(110, 132, 85, 'Pos Y:'));
		tab_group.add(new FlxText(212, 132, 85, 'Scale:'));

		tab_group.add(portFileInput);
		tab_group.add(imageInputText);
		tab_group.add(reloadBtn);
		tab_group.add(xStepper);
		tab_group.add(yStepper);
		tab_group.add(scaleStepper);
		tab_group.add(noAntialiasingCheckbox);
		tab_group.add(toggleBoxBtn);
		tab_group.add(loadCharBtn);
		tab_group.add(saveCharAsBtn);
		tab_group.add(quickCharBtn);
		tab_group.add(hint);
		tab_group.add(portPresetDropDown);
	}

	var animationDropDown:PsychUIDropDownMenu;
	var animationInputText:PsychUIInputText;
	var loopInputText:PsychUIInputText;
	var idleInputText:PsychUIInputText;
	var ghostModeBtn:PsychUIButton;

	function addPortraitAnimsUI()
	{
		var tab_group = UI_box.getTab('Portrait Anims').menu;

		animationDropDown = new PsychUIDropDownMenu(10, 24, [''], function(id:Int, animation:String)
		{
			if (_updatingUI || animation == null || animation.length == 0) return;
			selectPortraitAnim(animation);
		}, 145);

		ghostModeBtn = new PsychUIButton(182, 22, 'Ghosts: Both', cycleGhostMode, 126);

		animationInputText = new PsychUIInputText(10, 68, 135, '', 8);
		loopInputText = new PsychUIInputText(10, 110, 298, '', 8);
		idleInputText = new PsychUIInputText(10, 152, 298, '', 8);

		var addUpdateButton:PsychUIButton = new PsychUIButton(10, 186, "Add / Update", function()
		{
			var theAnim:String = animationInputText.text.trim();
			if (theAnim.length == 0)
			{
				showStatus('Animation name cannot be empty!', FlxColor.RED);
				return;
			}
			if (character.jsonFile.animations == null) character.jsonFile.animations = [];

			var updated:Bool = false;
			for (i in 0...character.jsonFile.animations.length)
			{
				var animArray:DialogueAnimArray = character.jsonFile.animations[i];
				if (animArray != null && animArray.anim.trim() == theAnim)
				{
					animArray.loop_name = loopInputText.text;
					animArray.idle_name = idleInputText.text;
					updated = true;
					break;
				}
			}

			if (!updated)
			{
				character.jsonFile.animations.push({
					anim: theAnim,
					loop_name: loopInputText.text,
					loop_offsets: [0, 0],
					idle_name: idleInputText.text,
					idle_offsets: [0, 0]
				});
			}

			character.reloadAnimations();
			ghostLoop.reloadAnimations();
			ghostIdle.reloadAnimations();
			reloadAnimationsDropDown();
			selectPortraitAnim(theAnim);
			portraitUnsaved = true;
			showStatus((updated ? 'Updated anim: ' : 'Added anim: ') + theAnim);
		}, 105);

		var removeButton:PsychUIButton = new PsychUIButton(122, 186, "Remove", function()
		{
			var target:String = animationInputText.text.trim();
			if (character.jsonFile.animations == null) return;
			for (animArray in character.jsonFile.animations)
			{
				if (animArray != null && animArray.anim.trim() == target)
				{
					character.jsonFile.animations.remove(animArray);
					character.reloadAnimations();
					ghostLoop.reloadAnimations();
					ghostIdle.reloadAnimations();
					reloadAnimationsDropDown();
					if (character.jsonFile.animations.length > 0)
						selectPortraitAnim(character.jsonFile.animations[0].anim);
					else
					{
						curSelectedAnim = '';
						animationInputText.text = '';
						loopInputText.text = '';
						idleInputText.text = '';
						offsetLoopText.text = 'Loop: [0, 0]';
						offsetIdleText.text = 'Idle: [0, 0]';
					}
					portraitUnsaved = true;
					showStatus('Removed anim: $target');
					break;
				}
			}
		}, 82);
		removeButton.normalStyle.bgColor = FlxColor.RED;
		removeButton.normalStyle.textColor = FlxColor.WHITE;

		var resetOffBtn:PsychUIButton = new PsychUIButton(210, 186, "Reset [0,0]", resetCurrentAnimOffsets, 98);

		var hint:FlxText = new FlxText(10, 220, 298, 'LMB Drag / WASD: Loop Offset (Red)\nRMB Drag / Arrows: Idle Offset (Blue)\nWheel/MMB: Zoom/Pan | Ctrl+Z/Y: Undo\nCtrl+S: Quick Save Portrait | H: Ghosts');
		hint.alpha = 0.75;

		tab_group.add(new FlxText(10, 8, 120, 'Animations:'));
		tab_group.add(new FlxText(10, 52, 130, 'Animation Name:'));
		tab_group.add(new FlxText(10, 94, 220, 'Loop XML Prefix:'));
		tab_group.add(new FlxText(10, 136, 220, 'Idle / Finished XML Prefix:'));

		tab_group.add(ghostModeBtn);
		tab_group.add(animationInputText);
		tab_group.add(loopInputText);
		tab_group.add(idleInputText);
		tab_group.add(addUpdateButton);
		tab_group.add(removeButton);
		tab_group.add(resetOffBtn);
		tab_group.add(hint);
		tab_group.add(animationDropDown);
	}

	function cycleGhostMode():Void
	{
		currentGhosts = (currentGhosts + 1) % 3;
		applyGhostVisibility();
	}

	function applyGhostVisibility():Void
	{
		if (UI_box.selectedName != 'Portrait Anims') return;
		ghostLoop.visible = (currentGhosts != 1);
		ghostIdle.visible = (currentGhosts != 2);
		ghostLoop.alpha = (currentGhosts == 2) ? 1 : 0.6;
		ghostIdle.alpha = (currentGhosts == 1) ? 1 : 0.6;
		if (ghostModeBtn != null)
			ghostModeBtn.text.text = ['Ghosts: Both', 'Ghosts: Idle', 'Ghosts: Loop'][currentGhosts];
	}

	function updatePosButtons():Void
	{
		var cur:String = character.jsonFile.dialogue_pos;
		var keys:Array<String> = ['left', 'center', 'right'];
		for (i => btn in posBtns)
		{
			var active:Bool = (keys[i] == cur) || (i == 2 && cur != 'left' && cur != 'center');
			btn.normalStyle.bgColor = active ? 0xFF2B6CB0 : 0xFF555555;
			btn.normalStyle.textColor = FlxColor.WHITE;
		}
	}

	function applyCharacterAntialiasing():Void
	{
		var aa:Bool = (character.jsonFile.no_antialiasing != true) && ClientPrefs.data.antialiasing;
		character.antialiasing = aa;
		ghostLoop.antialiasing = aa;
		ghostIdle.antialiasing = aa;
	}

	function syncPortraitUI():Void
	{
		if (imageInputText == null || character == null || character.jsonFile == null) return;
		if (character.jsonFile.position == null || character.jsonFile.position.length < 2)
			character.jsonFile.position = [0, 0];

		_updatingUI = true;
		portFileInput.text = curPortraitName;
		imageInputText.text = character.jsonFile.image != null ? character.jsonFile.image : '';
		xStepper.value = Math.round(character.jsonFile.position[0]);
		yStepper.value = Math.round(character.jsonFile.position[1]);
		scaleStepper.value = character.jsonFile.scale;
		noAntialiasingCheckbox.checked = (character.jsonFile.no_antialiasing == true);
		if (portPresetDropDown != null && portPresetDropDown.list.contains(curPortraitName))
			portPresetDropDown.selectedLabel = curPortraitName;
		updatePosButtons();
		_updatingUI = false;
	}

	function selectPortraitAnim(animation:String):Void
	{
		if (animation == null || !character.dialogueAnimations.exists(animation)) return;
		curSelectedAnim = animation;
		ghostLoop.playAnim(animation);
		ghostIdle.playAnim(animation, true);

		var animShit:DialogueAnimArray = character.dialogueAnimations.get(curSelectedAnim);
		if (animShit != null)
		{
			if (animShit.loop_offsets == null || animShit.loop_offsets.length < 2) animShit.loop_offsets = [0, 0];
			if (animShit.idle_offsets == null || animShit.idle_offsets.length < 2) animShit.idle_offsets = [0, 0];
			offsetLoopText.text = 'Loop (Red): [${animShit.loop_offsets[0]}, ${animShit.loop_offsets[1]}]';
			offsetIdleText.text = 'Idle (Blue): [${animShit.idle_offsets[0]}, ${animShit.idle_offsets[1]}]';

			_updatingUI = true;
			animationDropDown.selectedLabel = animShit.anim;
			animationInputText.text = animShit.anim;
			loopInputText.text = animShit.loop_name != null ? animShit.loop_name : '';
			idleInputText.text = animShit.idle_name != null ? animShit.idle_name : '';
			_updatingUI = false;
		}
	}

	function reloadAnimationsDropDown():Void
	{
		var animArray:Array<String> = [];
		if (character.jsonFile.animations != null)
		{
			for (anim in character.jsonFile.animations)
				if (anim != null && anim.anim != null) animArray.push(anim.anim);
		}
		if (animArray.length < 1) animArray = [''];

		_updatingUI = true;
		if (animationDropDown != null)
		{
			animationDropDown.list = animArray;
			if (curSelectedAnim != null && animArray.contains(curSelectedAnim))
				animationDropDown.selectedLabel = curSelectedAnim;
		}
		if (expressionDropDown != null)
		{
			expressionDropDown.list = animArray.copy();
			var curExpr:String = dialogueFile.dialogue[curSelected].expression;
			if (curExpr != null && animArray.contains(curExpr))
				expressionDropDown.selectedLabel = curExpr;
		}
		_updatingUI = false;
	}

	function copyDefaultLine():DialogueLine
	{
		return {
			portrait: defaultLine.portrait,
			expression: defaultLine.expression,
			text: defaultLine.text,
			boxState: defaultLine.boxState,
			speed: defaultLine.speed,
			sound: ''
		};
	}

	function addNewDialogueLine(duplicate:Bool):Void
	{
		var line:DialogueLine;
		if (duplicate)
		{
			var cur = dialogueFile.dialogue[curSelected];
			line = {
				portrait: cur.portrait,
				expression: cur.expression,
				text: cur.text,
				boxState: cur.boxState,
				speed: cur.speed,
				sound: cur.sound
			};
		}
		else line = copyDefaultLine();

		dialogueFile.dialogue.insert(curSelected + 1, line);
		dialogueUnsaved = true;
		changeText(1);
		showStatus(duplicate ? 'Duplicated line' : 'Added line');
	}

	function removeCurrentDialogueLine():Void
	{
		dialogueFile.dialogue.remove(dialogueFile.dialogue[curSelected]);
		if (dialogueFile.dialogue.length < 1)
			dialogueFile.dialogue = [copyDefaultLine()];
		dialogueUnsaved = true;
		changeText(0);
		showStatus('Removed line');
	}

	function swapDialogueLine(dir:Int):Void
	{
		var target:Int = curSelected + dir;
		if (target < 0 || target >= dialogueFile.dialogue.length) return;
		var tmp = dialogueFile.dialogue[curSelected];
		dialogueFile.dialogue[curSelected] = dialogueFile.dialogue[target];
		dialogueFile.dialogue[target] = tmp;
		curSelected = target;
		dialogueUnsaved = true;
		changeText(0);
		showStatus('Moved line to #${curSelected + 1}');
	}

	function applyLinePortrait(name:String):Void
	{
		var trimmed:String = name != null ? name.trim() : '';
		dialogueFile.dialogue[curSelected].portrait = trimmed;
		dialogueUnsaved = true;
		loadPortraitByName(trimmed, false);
		reloadText(false);
		updateTextBox();
	}

	function loadPortraitByName(name:String, syncToLine:Bool = true):Void
	{
		if (name == null || name.trim().length == 0) return;
		curPortraitName = name.trim();
		_loadedPortraitPath = null;
		character.reloadCharacterJson(curPortraitName);
		portraitUnsaved = false;
		undoStack = [];
		redoStack = [];
		reloadCharacter();
		syncPortraitUI();
		updateTextBox();
		if (syncToLine)
		{
			dialogueFile.dialogue[curSelected].portrait = curPortraitName;
			_updatingUI = true;
			characterInputText.text = curPortraitName;
			if (portraitDropDown != null && portraitDropDown.list.contains(curPortraitName))
				portraitDropDown.selectedLabel = curPortraitName;
			_updatingUI = false;
		}
		if (UI_box.selectedName == 'Portrait Anims' && curSelectedAnim.length > 0)
			selectPortraitAnim(curSelectedAnim);
	}

	function updateTextBox()
	{
		box.flipX = false;
		var isAngry:Bool = (UI_box.selectedName == 'Dialogue') && angryCheckbox.checked;
		var anim:String = isAngry ? 'angry' : 'normal';

		switch (character.jsonFile.dialogue_pos)
		{
			case 'left':
				box.flipX = true;
			case 'center':
				anim = isAngry ? 'center-angry' : 'center';
		}
		box.animation.play(anim, true);
		DialogueBoxPsych.updateBoxOffsets(box);
	}

	function updateCharacterPositionOnly():Void
	{
		if (character.jsonFile.position == null || character.jsonFile.position.length < 2)
			character.jsonFile.position = [0, 0];

		character.x = DialogueBoxPsych.LEFT_CHAR_X;
		character.y = DialogueBoxPsych.DEFAULT_CHAR_Y;
		switch (character.jsonFile.dialogue_pos)
		{
			case 'right':
				character.x = FlxG.width - character.width + DialogueBoxPsych.RIGHT_CHAR_X;
			case 'center':
				character.x = FlxG.width * 0.5 - character.width * 0.5;
		}
		character.x += character.jsonFile.position[0] + mainGroup.x;
		character.y += character.jsonFile.position[1] + mainGroup.y;
		ghostLoop.setPosition(character.x, character.y);
		ghostIdle.setPosition(character.x, character.y);
	}

	function reloadCharacter(showErr:Bool = false)
	{
		var img:String = character.jsonFile.image != null ? character.jsonFile.image.trim() : '';
		if (img.length == 0 || !Paths.fileExists('images/dialogue/' + img + '.png', IMAGE) || !Paths.fileExists('images/dialogue/' + img + '.xml', TEXT))
		{
			if (showErr) showStatus('Missing images/dialogue/$img (.png/.xml)', FlxColor.RED);
			return;
		}

		var charsArray:Array<DialogueCharacter> = [character, ghostLoop, ghostIdle];
		for (char in charsArray)
		{
			char.frames = Paths.getSparrowAtlas('dialogue/' + img);
			char.jsonFile = character.jsonFile;
			char.reloadAnimations();
			char.setGraphicSize(Std.int(char.width * DialogueCharacter.DEFAULT_SCALE * character.jsonFile.scale));
			char.updateHitbox();
		}
		applyCharacterAntialiasing();
		updateCharacterPositionOnly();

		var anims = character.jsonFile.animations;
		if (anims != null && anims.length > 0)
		{
			curAnim = Std.int(FlxMath.bound(curAnim, 0, anims.length - 1));
			character.playAnim(anims[curAnim].anim);
			if (curSelectedAnim == '' || !character.dialogueAnimations.exists(curSelectedAnim))
				curSelectedAnim = anims[0].anim;
			selectPortraitAnim(curSelectedAnim);
		}
		else
		{
			curAnim = 0;
			curSelectedAnim = '';
		}
		characterAnimSpeed();
		reloadAnimationsDropDown();
		updateAnimText();
	}

	function updateAnimText():Void
	{
		var anims = character.jsonFile.animations;
		if (anims != null && anims.length > 0 && curAnim >= 0 && curAnim < anims.length)
			animText.text = 'Expression: ${anims[curAnim].anim} (${curAnim + 1} / ${anims.length}) [W/S]';
		else
			animText.text = 'ERROR! NO ANIMATIONS FOUND';
	}

	function reloadText(skipDialogue:Bool)
	{
		var textToType:String = lineInputText.text;
		if (textToType == null || textToType.length < 1) textToType = ' ';

		daText.text = textToType;

		if (skipDialogue)
			daText.finishText();
		else if (daText.delay > 0)
		{
			if (character.jsonFile.animations != null && character.jsonFile.animations.length > curAnim && character.jsonFile.animations[curAnim] != null)
				character.playAnim(character.jsonFile.animations[curAnim].anim);
			characterAnimSpeed();
		}

		daText.y = DialogueBoxPsych.DEFAULT_TEXT_Y;
		if (daText.rows > 2) daText.y -= DialogueBoxPsych.LONG_TEXT_ADD;

		#if DISCORD_ALLOWED
		var rpcText:String = lineInputText.text;
		if (rpcText == null || rpcText.length < 1) rpcText = '(Empty)';
		if (rpcText.length < 3) rpcText += '   ';
		DiscordClient.changePresence("Dialogue Editor", rpcText);
		#end
	}

	function updateTipText():Void
	{
		tipText.text = switch (UI_box.selectedName)
		{
			case 'Portrait':
				'Wheel/Q,E: Zoom | MMB/IJKL: Pan | RMB: Position | R: Reset Cam | H: Bubble | Ctrl+S: Save Char';
			case 'Portrait Anims':
				'LMB/WASD: Loop (Red) | RMB/Arrows: Idle (Blue) | Wheel/MMB: Cam | H: Ghosts | Ctrl+Z/Y: Undo';
			default:
				'A/D: Line | Shift+A/D: Reorder | W/S: Expr | P/O: Add/Del | Ctrl+D: Dup | Space: Replay | Ctrl+S: Save';
		}
	}

	function onTabChanged(tabName:String):Void
	{
		flushKeyUndo();
		_lastTab = tabName;
		var isAnims:Bool = (tabName == 'Portrait Anims');
		var isPortrait:Bool = (tabName == 'Portrait');

		if (isAnims)
		{
			hudGroup.alpha = 0;
			character.alpha = 0;
			currentGhosts = 0;
			applyGhostVisibility();
			offsetLoopText.visible = true;
			offsetIdleText.visible = true;
			headerText.visible = false;
			animText.visible = false;
			zoomText.visible = true;
			if (curSelectedAnim.length > 0 && character.dialogueAnimations.exists(curSelectedAnim))
				selectPortraitAnim(curSelectedAnim);
			else if (character.jsonFile.animations != null && character.jsonFile.animations.length > 0)
				selectPortraitAnim(character.jsonFile.animations[0].anim);
		}
		else
		{
			hudGroup.alpha = 1;
			hudGroup.visible = true;
			character.alpha = 1;
			ghostLoop.alpha = 0;
			ghostIdle.alpha = 0;
			offsetLoopText.visible = false;
			offsetIdleText.visible = false;
			headerText.visible = !isPortrait;
			animText.visible = true;
			zoomText.visible = isPortrait;
			if (!isPortrait)
			{
				camGame.zoom = 1;
				mainGroup.setPosition(0, 0);
				hudGroup.setPosition(0, 0);
				updateCharacterPositionOnly();
				reloadText(false);
			}
			else
			{
				syncPortraitUI();
				zoomText.text = 'Zoom: ' + FlxMath.roundDecimal(camGame.zoom, 2) + 'x';
			}
			updateTextBox();
			updateAnimText();
		}
		updateTipText();
	}

	function pushUndo(type:Int, anim:String, ox:Int, oy:Int, nx:Int, ny:Int):Void
	{
		if (ox == nx && oy == ny) return;
		undoStack.push({type: type, anim: anim, oldX: ox, oldY: oy, newX: nx, newY: ny});
		if (undoStack.length > 50) undoStack.shift();
		redoStack = [];
	}

	function flushKeyUndo():Void
	{
		if (_keyDraggingType < 0) return;
		var t:Int = _keyDraggingType;
		_keyDraggingType = -1;
		if (t == UNDO_POS)
		{
			pushUndo(UNDO_POS, '', _keyStartX, _keyStartY, Math.round(character.jsonFile.position[0]), Math.round(character.jsonFile.position[1]));
		}
		else if (character.dialogueAnimations.exists(_keyAnim))
		{
			var a = character.dialogueAnimations.get(_keyAnim);
			var cur = (t == UNDO_LOOP) ? a.loop_offsets : a.idle_offsets;
			pushUndo(t, _keyAnim, _keyStartX, _keyStartY, cur[0], cur[1]);
		}
	}

	function applyUndoEntry(e:DialoguePortraitUndo, useNew:Bool):Void
	{
		var vx:Int = useNew ? e.newX : e.oldX;
		var vy:Int = useNew ? e.newY : e.oldY;
		if (e.type == UNDO_POS)
		{
			character.jsonFile.position[0] = vx;
			character.jsonFile.position[1] = vy;
			syncPortraitUI();
			updateCharacterPositionOnly();
			portraitUnsaved = true;
			showStatus('Position: [$vx, $vy]');
		}
		else if (character.dialogueAnimations.exists(e.anim))
		{
			var a = character.dialogueAnimations.get(e.anim);
			if (e.type == UNDO_LOOP)
			{
				a.loop_offsets[0] = vx;
				a.loop_offsets[1] = vy;
				ghostLoop.offset.set(vx, vy);
			}
			else
			{
				a.idle_offsets[0] = vx;
				a.idle_offsets[1] = vy;
				ghostIdle.offset.set(vx, vy);
			}
			selectPortraitAnim(e.anim);
			portraitUnsaved = true;
			showStatus((e.type == UNDO_LOOP ? 'Loop: ' : 'Idle: ') + '[$vx, $vy]');
		}
	}

	function resetCurrentAnimOffsets():Void
	{
		if (curSelectedAnim == '' || !character.dialogueAnimations.exists(curSelectedAnim)) return;
		var a = character.dialogueAnimations.get(curSelectedAnim);
		pushUndo(UNDO_LOOP, curSelectedAnim, a.loop_offsets[0], a.loop_offsets[1], 0, 0);
		pushUndo(UNDO_IDLE, curSelectedAnim, a.idle_offsets[0], a.idle_offsets[1], 0, 0);
		a.loop_offsets[0] = a.loop_offsets[1] = 0;
		a.idle_offsets[0] = a.idle_offsets[1] = 0;
		ghostLoop.offset.set(0, 0);
		ghostIdle.offset.set(0, 0);
		selectPortraitAnim(curSelectedAnim);
		portraitUnsaved = true;
		showStatus('Reset offsets for $curSelectedAnim');
	}

	public function UIEvent(id:String, sender:Dynamic)
	{
		if (id == PsychUIButton.CLICK_EVENT || id == PsychUIDropDownMenu.CLICK_EVENT || id == PsychUIBox.CLICK_EVENT || id == PsychUICheckBox.CLICK_EVENT)
			_ignoreMouseThisFrame = true;

		if (id == PsychUIBox.CLICK_EVENT && sender == UI_box && UI_box.selectedName != _lastTab)
			onTabChanged(UI_box.selectedName);

		if (_updatingUI) return;

		if (id == PsychUIInputText.CHANGE_EVENT && (sender is PsychUIInputText))
		{
			if (sender == characterInputText)
			{
				applyLinePortrait(characterInputText.text);
			}
			else if (sender == lineInputText)
			{
				dialogueFile.dialogue[curSelected].text = lineInputText.text;
				reloadText(true);
				dialogueUnsaved = true;
			}
			else if (sender == soundInputText)
			{
				daText.finishText();
				dialogueFile.dialogue[curSelected].sound = soundInputText.text;
				daText.sound = soundInputText.text != null ? soundInputText.text : '';
				dialogueUnsaved = true;
			}
			else if (sender == portFileInput)
			{
				curPortraitName = portFileInput.text.trim();
				_loadedPortraitPath = null;
			}
			else if (sender == imageInputText)
			{
				character.jsonFile.image = imageInputText.text.trim();
				portraitUnsaved = true;
			}
		}
		else if (id == PsychUINumericStepper.CHANGE_EVENT && (sender is PsychUINumericStepper))
		{
			if (sender == speedStepper)
			{
				var spd:Float = speedStepper.value;
				if (Math.isNaN(spd) || spd < 0.001) spd = 0.0;
				dialogueFile.dialogue[curSelected].speed = spd;
				daText.delay = spd;
				reloadText(false);
				dialogueUnsaved = true;
			}
			else if (sender == scaleStepper)
			{
				character.jsonFile.scale = scaleStepper.value;
				reloadCharacter();
				portraitUnsaved = true;
			}
			else if (sender == xStepper || sender == yStepper)
			{
				character.jsonFile.position[0] = Math.round(xStepper.value);
				character.jsonFile.position[1] = Math.round(yStepper.value);
				updateCharacterPositionOnly();
				portraitUnsaved = true;
			}
		}
	}

	function isMouseOverUI():Bool
	{
		var w:Float = UI_box.bg != null ? UI_box.bg.width : UI_box.width;
		var h:Float = UI_box.isMinimized ? 20 : (UI_box.bg != null ? UI_box.bg.height : UI_box.height);
		return _uiMouse.x >= UI_box.x && _uiMouse.x <= UI_box.x + w && _uiMouse.y >= UI_box.y && _uiMouse.y <= UI_box.y + h;
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if (transitioning) return;

		FlxG.mouse.getScreenPosition(camHUD, _uiMouse);
		var dxUi:Float = _uiMouse.x - _prevUiX;
		var dyUi:Float = _uiMouse.y - _prevUiY;

		if (statusTimer > 0)
		{
			statusTimer -= elapsed;
			if (statusTimer <= 0) statusTxt.text = '';
			else if (statusTimer < 0.5) statusTxt.alpha = statusTimer / 0.5;
		}

		if (UI_box.selectedName != _lastTab)
			onTabChanged(UI_box.selectedName);

		if (character.animation.curAnim != null)
		{
			if (daText.finishedText)
			{
				if (character.animationIsLoop() && character.animation.curAnim.finished)
					character.playAnim(character.animation.curAnim.name, true);
			}
			else if (character.animation.curAnim.finished)
			{
				character.animation.curAnim.restart();
			}
		}

		if (PsychUIInputText.focusOn != null)
		{
			ClientPrefs.toggleVolumeKeys(false);
			if (FlxG.keys.justPressed.ESCAPE) PsychUIInputText.focusOn = null;
			_prevUiX = _uiMouse.x;
			_prevUiY = _uiMouse.y;
			_ignoreMouseThisFrame = false;
			return;
		}
		ClientPrefs.toggleVolumeKeys(true);

		if (FlxG.keys.justPressed.ESCAPE)
		{
			if (!dialogueUnsaved && !portraitUnsaved)
			{
				MusicBeatState.switchState(new states.editors.MasterEditorMenu());
				FlxG.sound.playMusic(Paths.music('freakyMenu'));
				transitioning = true;
			}
			else openSubState(new ExitConfirmationPrompt(function() transitioning = true));
			return;
		}

		var tab:String = UI_box.selectedName;
		var overUI:Bool = isMouseOverUI();

		if (FlxG.keys.pressed.CONTROL && FlxG.keys.justPressed.S)
		{
			if (tab == 'Dialogue')
			{
				if (FlxG.keys.pressed.SHIFT) saveDialogue();
				else quickSaveDialogue();
			}
			else
			{
				if (FlxG.keys.pressed.SHIFT) savePortraitDialog();
				else quickSavePortrait();
			}
			_prevUiX = _uiMouse.x;
			_prevUiY = _uiMouse.y;
			_ignoreMouseThisFrame = false;
			return;
		}

		if (tab == 'Dialogue')
		{
			if (FlxG.keys.justPressed.SPACE)
				reloadText(false);

			if (FlxG.keys.pressed.CONTROL && FlxG.keys.justPressed.D)
				addNewDialogueLine(true);

			if (FlxG.keys.justPressed.A)
			{
				if (FlxG.keys.pressed.SHIFT) swapDialogueLine(-1);
				else changeText(-1);
			}
			else if (FlxG.keys.justPressed.D && !FlxG.keys.pressed.CONTROL)
			{
				if (FlxG.keys.pressed.SHIFT) swapDialogueLine(1);
				else changeText(1);
			}

			if ((FlxG.keys.justPressed.W || FlxG.keys.justPressed.S) && character.jsonFile.animations != null && character.jsonFile.animations.length > 0)
			{
				curAnim = FlxMath.wrap(curAnim + (FlxG.keys.justPressed.W ? -1 : 1), 0, character.jsonFile.animations.length - 1);
				var animToPlay:String = character.jsonFile.animations[curAnim].anim;
				if (character.dialogueAnimations.exists(animToPlay))
				{
					character.playAnim(animToPlay, daText.finishedText);
					dialogueFile.dialogue[curSelected].expression = animToPlay;
					dialogueUnsaved = true;
					_updatingUI = true;
					if (expressionDropDown != null) expressionDropDown.selectedLabel = animToPlay;
					_updatingUI = false;
				}
				updateAnimText();
			}

			if (FlxG.keys.justPressed.O) removeCurrentDialogueLine();
			else if (FlxG.keys.justPressed.P) addNewDialogueLine(false);
		}
		else
		{
			var shiftMult:Float = FlxG.keys.pressed.SHIFT ? 4.0 : 1.0;
			var offStep:Int = FlxG.keys.pressed.SHIFT ? 10 : 1;
			var camSpeed:Float = 350 * shiftMult;

			if (FlxG.keys.pressed.J) mainGroup.x += camSpeed * elapsed;
			if (FlxG.keys.pressed.L) mainGroup.x -= camSpeed * elapsed;
			if (FlxG.keys.pressed.I) mainGroup.y += camSpeed * elapsed;
			if (FlxG.keys.pressed.K) mainGroup.y -= camSpeed * elapsed;

			if (!overUI && FlxG.mouse.justPressedMiddle) _isPanning = true;
			if (_isPanning)
			{
				if (FlxG.mouse.pressedMiddle)
				{
					mainGroup.x += dxUi / camGame.zoom;
					mainGroup.y += dyUi / camGame.zoom;
				}
				else _isPanning = false;
			}

			var lastZoom:Float = camGame.zoom;
			if (FlxG.keys.justPressed.R && !FlxG.keys.pressed.CONTROL)
			{
				camGame.zoom = 1;
				mainGroup.setPosition(0, 0);
				hudGroup.visible = true;
			}
			else if (!overUI && FlxG.mouse.wheel != 0)
			{
				camGame.zoom = FlxMath.bound(camGame.zoom * Math.pow(1.15, FlxG.mouse.wheel), 0.2, 2.5);
			}
			else if (FlxG.keys.pressed.Q && camGame.zoom > 0.2)
				camGame.zoom = Math.max(0.2, camGame.zoom - elapsed * camGame.zoom * shiftMult);
			else if (FlxG.keys.pressed.E && camGame.zoom < 2.5)
				camGame.zoom = Math.min(2.5, camGame.zoom + elapsed * camGame.zoom * shiftMult);

			if (lastZoom != camGame.zoom)
				zoomText.text = 'Zoom: ' + FlxMath.roundDecimal(camGame.zoom, 2) + 'x';

			if (FlxG.keys.justPressed.H)
			{
				if (tab == 'Portrait Anims') cycleGhostMode();
				else hudGroup.visible = !hudGroup.visible;
			}

			if (FlxG.keys.pressed.CONTROL)
			{
				if (FlxG.keys.justPressed.Z)
				{
					flushKeyUndo();
					if (FlxG.keys.pressed.SHIFT)
					{
						if (redoStack.length > 0)
						{
							var e = redoStack.pop();
							undoStack.push(e);
							applyUndoEntry(e, true);
						}
					}
					else if (undoStack.length > 0)
					{
						var e = undoStack.pop();
						redoStack.push(e);
						applyUndoEntry(e, false);
					}
				}
				else if (FlxG.keys.justPressed.Y && redoStack.length > 0)
				{
					flushKeyUndo();
					var e = redoStack.pop();
					undoStack.push(e);
					applyUndoEntry(e, true);
				}
				else if (FlxG.keys.justPressed.R && tab == 'Portrait Anims')
				{
					resetCurrentAnimOffsets();
				}
			}

			if (tab == 'Portrait')
			{
				if (FlxG.keys.justPressed.SPACE && character.jsonFile.animations != null && character.jsonFile.animations.length > 0)
				{
					character.playAnim(character.jsonFile.animations[curAnim].anim);
					daText.resetDialogue();
					updateTextBox();
				}

				if ((FlxG.keys.justPressed.W || FlxG.keys.justPressed.S) && !FlxG.keys.pressed.CONTROL && character.jsonFile.animations != null && character.jsonFile.animations.length > 0)
				{
					curAnim = FlxMath.wrap(curAnim + (FlxG.keys.justPressed.W ? -1 : 1), 0, character.jsonFile.animations.length - 1);
					var name:String = character.jsonFile.animations[curAnim].anim;
					if (character.dialogueAnimations.exists(name))
						character.playAnim(name, daText.finishedText);
					updateAnimText();
				}

				if (!overUI && !_ignoreMouseThisFrame && FlxG.mouse.justPressedRight)
				{
					_dragMode = UNDO_POS;
					_dragStartX = Math.round(character.jsonFile.position[0]);
					_dragStartY = Math.round(character.jsonFile.position[1]);
					_dragAccX = _dragStartX;
					_dragAccY = _dragStartY;
				}
				if (_dragMode == UNDO_POS)
				{
					if (FlxG.mouse.pressedRight)
					{
						if (dxUi != 0 || dyUi != 0)
						{
							_dragAccX += dxUi / camGame.zoom;
							_dragAccY += dyUi / camGame.zoom;
							var rx:Int = Math.round(_dragAccX);
							var ry:Int = Math.round(_dragAccY);
							if (rx != Math.round(character.jsonFile.position[0]) || ry != Math.round(character.jsonFile.position[1]))
							{
								character.jsonFile.position[0] = rx;
								character.jsonFile.position[1] = ry;
								syncPortraitUI();
								updateCharacterPositionOnly();
								portraitUnsaved = true;
							}
						}
					}
					else
					{
						_dragMode = -1;
						pushUndo(UNDO_POS, '', _dragStartX, _dragStartY, Math.round(character.jsonFile.position[0]), Math.round(character.jsonFile.position[1]));
					}
				}
			}
			else if (tab == 'Portrait Anims' && curSelectedAnim != '' && character.dialogueAnimations.exists(curSelectedAnim))
			{
				var animShit:DialogueAnimArray = character.dialogueAnimations.get(curSelectedAnim);
				var movedLoop:Bool = false;
				var movedIdle:Bool = false;

				var loopP = [FlxG.keys.justPressed.A, FlxG.keys.justPressed.D, FlxG.keys.justPressed.W, FlxG.keys.justPressed.S];
				var loopH = [FlxG.keys.pressed.A, FlxG.keys.pressed.D, FlxG.keys.pressed.W, FlxG.keys.pressed.S];
				if (loopP.contains(true) && !FlxG.keys.pressed.CONTROL)
				{
					if (_keyDraggingType != UNDO_LOOP)
					{
						flushKeyUndo();
						_keyDraggingType = UNDO_LOOP;
						_keyAnim = curSelectedAnim;
						_keyStartX = animShit.loop_offsets[0];
						_keyStartY = animShit.loop_offsets[1];
					}
					animShit.loop_offsets[0] += ((loopP[0] ? 1 : 0) - (loopP[1] ? 1 : 0)) * offStep;
					animShit.loop_offsets[1] += ((loopP[2] ? 1 : 0) - (loopP[3] ? 1 : 0)) * offStep;
					movedLoop = true;
				}
				if (loopH.contains(true) && !FlxG.keys.pressed.CONTROL)
				{
					_holdTimeA += elapsed;
					if (_holdTimeA > 0.4)
					{
						_holdElapsedA += elapsed;
						while (_holdElapsedA > (1 / 60))
						{
							animShit.loop_offsets[0] += ((loopH[0] ? 1 : 0) - (loopH[1] ? 1 : 0)) * offStep;
							animShit.loop_offsets[1] += ((loopH[2] ? 1 : 0) - (loopH[3] ? 1 : 0)) * offStep;
							_holdElapsedA -= (1 / 60);
							movedLoop = true;
						}
					}
				}
				else
				{
					_holdTimeA = _holdElapsedA = 0;
					if (_keyDraggingType == UNDO_LOOP) flushKeyUndo();
				}

				var idleP = [FlxG.keys.justPressed.LEFT, FlxG.keys.justPressed.RIGHT, FlxG.keys.justPressed.UP, FlxG.keys.justPressed.DOWN];
				var idleH = [FlxG.keys.pressed.LEFT, FlxG.keys.pressed.RIGHT, FlxG.keys.pressed.UP, FlxG.keys.pressed.DOWN];
				if (idleP.contains(true))
				{
					if (_keyDraggingType != UNDO_IDLE)
					{
						flushKeyUndo();
						_keyDraggingType = UNDO_IDLE;
						_keyAnim = curSelectedAnim;
						_keyStartX = animShit.idle_offsets[0];
						_keyStartY = animShit.idle_offsets[1];
					}
					animShit.idle_offsets[0] += ((idleP[0] ? 1 : 0) - (idleP[1] ? 1 : 0)) * offStep;
					animShit.idle_offsets[1] += ((idleP[2] ? 1 : 0) - (idleP[3] ? 1 : 0)) * offStep;
					movedIdle = true;
				}
				if (idleH.contains(true))
				{
					_holdTimeB += elapsed;
					if (_holdTimeB > 0.4)
					{
						_holdElapsedB += elapsed;
						while (_holdElapsedB > (1 / 60))
						{
							animShit.idle_offsets[0] += ((idleH[0] ? 1 : 0) - (idleH[1] ? 1 : 0)) * offStep;
							animShit.idle_offsets[1] += ((idleH[2] ? 1 : 0) - (idleH[3] ? 1 : 0)) * offStep;
							_holdElapsedB -= (1 / 60);
							movedIdle = true;
						}
					}
				}
				else
				{
					_holdTimeB = _holdElapsedB = 0;
					if (_keyDraggingType == UNDO_IDLE) flushKeyUndo();
				}

				if (!overUI && !_ignoreMouseThisFrame)
				{
					if (FlxG.mouse.justPressed)
					{
						_dragMode = UNDO_LOOP;
						_dragAnim = curSelectedAnim;
						_dragStartX = animShit.loop_offsets[0];
						_dragStartY = animShit.loop_offsets[1];
						_dragAccX = _dragStartX;
						_dragAccY = _dragStartY;
					}
					else if (FlxG.mouse.justPressedRight)
					{
						_dragMode = UNDO_IDLE;
						_dragAnim = curSelectedAnim;
						_dragStartX = animShit.idle_offsets[0];
						_dragStartY = animShit.idle_offsets[1];
						_dragAccX = _dragStartX;
						_dragAccY = _dragStartY;
					}
				}

				if (_dragMode == UNDO_LOOP)
				{
					if (FlxG.mouse.pressed)
					{
						if (dxUi != 0 || dyUi != 0)
						{
							_dragAccX -= dxUi / camGame.zoom;
							_dragAccY -= dyUi / camGame.zoom;
							var rx:Int = Math.round(_dragAccX);
							var ry:Int = Math.round(_dragAccY);
							if (rx != animShit.loop_offsets[0] || ry != animShit.loop_offsets[1])
							{
								animShit.loop_offsets[0] = rx;
								animShit.loop_offsets[1] = ry;
								movedLoop = true;
							}
						}
					}
					else
					{
						_dragMode = -1;
						pushUndo(UNDO_LOOP, _dragAnim, _dragStartX, _dragStartY, animShit.loop_offsets[0], animShit.loop_offsets[1]);
					}
				}
				else if (_dragMode == UNDO_IDLE)
				{
					if (FlxG.mouse.pressedRight)
					{
						if (dxUi != 0 || dyUi != 0)
						{
							_dragAccX -= dxUi / camGame.zoom;
							_dragAccY -= dyUi / camGame.zoom;
							var rx:Int = Math.round(_dragAccX);
							var ry:Int = Math.round(_dragAccY);
							if (rx != animShit.idle_offsets[0] || ry != animShit.idle_offsets[1])
							{
								animShit.idle_offsets[0] = rx;
								animShit.idle_offsets[1] = ry;
								movedIdle = true;
							}
						}
					}
					else
					{
						_dragMode = -1;
						pushUndo(UNDO_IDLE, _dragAnim, _dragStartX, _dragStartY, animShit.idle_offsets[0], animShit.idle_offsets[1]);
					}
				}

				if (movedLoop)
				{
					ghostLoop.offset.set(animShit.loop_offsets[0], animShit.loop_offsets[1]);
					offsetLoopText.text = 'Loop (Red): [${animShit.loop_offsets[0]}, ${animShit.loop_offsets[1]}]';
					portraitUnsaved = true;
				}
				if (movedIdle)
				{
					ghostIdle.offset.set(animShit.idle_offsets[0], animShit.idle_offsets[1]);
					offsetIdleText.text = 'Idle (Blue): [${animShit.idle_offsets[0]}, ${animShit.idle_offsets[1]}]';
					portraitUnsaved = true;
				}
			}

			ghostLoop.setPosition(character.x, character.y);
			ghostIdle.setPosition(character.x, character.y);
			hudGroup.x = mainGroup.x;
			hudGroup.y = mainGroup.y;
		}

		_prevUiX = _uiMouse.x;
		_prevUiY = _uiMouse.y;
		_ignoreMouseThisFrame = false;
	}

	function changeText(add:Int = 0)
	{
		curSelected = FlxMath.wrap(curSelected + add, 0, dialogueFile.dialogue.length - 1);
		var curDialogue:DialogueLine = dialogueFile.dialogue[curSelected];

		_updatingUI = true;
		characterInputText.text = curDialogue.portrait;
		if (portraitDropDown != null && portraitDropDown.list.contains(curDialogue.portrait))
			portraitDropDown.selectedLabel = curDialogue.portrait;
		lineInputText.text = curDialogue.text;
		angryCheckbox.checked = (curDialogue.boxState == 'angry');
		speedStepper.value = curDialogue.speed;
		if (curDialogue.sound == null) curDialogue.sound = '';
		soundInputText.text = curDialogue.sound;
		lineCounterTxt.text = '${curSelected + 1} / ${dialogueFile.dialogue.length}';
		_updatingUI = false;

		daText.delay = speedStepper.value;
		daText.sound = soundInputText.text;
		if (daText.sound != null && daText.sound.trim() == '') daText.sound = 'dialogue';

		if (curDialogue.portrait != curPortraitName || !portraitUnsaved)
		{
			curPortraitName = curDialogue.portrait;
			character.reloadCharacterJson(curPortraitName);
		}

		curAnim = 0;
		reloadCharacter();
		syncPortraitUI();
		reloadText(false);
		updateTextBox();

		if (character.jsonFile.animations != null && character.jsonFile.animations.length > 0)
		{
			for (num => animData in character.jsonFile.animations)
			{
				if (animData != null && animData.anim == curDialogue.expression)
				{
					curAnim = num;
					break;
				}
			}
			var selectedAnim:String = character.jsonFile.animations[curAnim].anim;
			character.playAnim(selectedAnim, daText.finishedText);
			_updatingUI = true;
			if (expressionDropDown != null) expressionDropDown.selectedLabel = selectedAnim;
			_updatingUI = false;
		}
		updateAnimText();
		characterAnimSpeed();

		headerText.text = 'Line ${curSelected + 1} / ${dialogueFile.dialogue.length} (${curDialogue.portrait})';
	}

	function characterAnimSpeed()
	{
		if (character.animation.curAnim != null)
		{
			var speed:Float = speedStepper.value;
			var rate:Float = 24 - (((speed - 0.05) / 5) * 480);
			if (rate < 12) rate = 12;
			else if (rate > 48) rate = 48;
			character.animation.curAnim.frameRate = rate;
		}
	}

	var _file:FileReference = null;
	var _fileMode:Int = 0;

	function cleanupFileRef():Void
	{
		if (_file == null) return;
		var ev = #if desktop Event.SELECT #else Event.COMPLETE #end;
		switch (_fileMode)
		{
			case 1: _file.removeEventListener(ev, onDialogueLoadComplete);
			case 2: _file.removeEventListener(ev, onDialogueSaveComplete);
			case 3: _file.removeEventListener(ev, onPortraitLoadComplete);
			case 4: _file.removeEventListener(ev, onPortraitSaveComplete);
		}
		_file.removeEventListener(Event.CANCEL, onFileCancel);
		_file.removeEventListener(IOErrorEvent.IO_ERROR, onFileError);
		_file = null;
		_fileMode = 0;
	}

	function loadDialogue()
	{
		if (_file != null) return;
		var jsonFilter:FileFilter = new FileFilter('JSON', 'json');
		_fileMode = 1;
		_file = new FileReference();
		_file.addEventListener(#if desktop Event.SELECT #else Event.COMPLETE #end, onDialogueLoadComplete);
		_file.addEventListener(Event.CANCEL, onFileCancel);
		_file.addEventListener(IOErrorEvent.IO_ERROR, onFileError);
		_file.browse([#if !mac jsonFilter #end]);
	}

	function onDialogueLoadComplete(_):Void
	{
		if (_file == null) return;
		#if sys
		var fullPath:String = null;
		var name:String = _file.name;
		@:privateAccess
		if (_file.__path != null) fullPath = _file.__path;
		cleanupFileRef();

		if (fullPath != null)
		{
			var rawJson:String = File.getContent(fullPath);
			if (rawJson != null)
			{
				var loadedDialog:DialogueFile = cast Json.parse(rawJson);
				if (loadedDialog != null && loadedDialog.dialogue != null && loadedDialog.dialogue.length > 0)
				{
					dialogueFile = loadedDialog;
					_loadedDialoguePath = fullPath;
					dialogueUnsaved = false;
					curSelected = 0;
					changeText(0);
					showStatus('Loaded dialogue: $name', FlxColor.LIME);
					return;
				}
			}
		}
		showStatus('Invalid dialogue JSON!', FlxColor.RED);
		#else
		cleanupFileRef();
		#end
	}

	function quickSaveDialogue():Void
	{
		#if sys
		var data:String = haxe.Json.stringify(dialogueFile, "\t");
		if (_loadedDialoguePath != null && FileSystem.exists(_loadedDialoguePath) && data.length > 0)
		{
			try
			{
				File.saveContent(_loadedDialoguePath, data);
				dialogueUnsaved = false;
				showStatus('Quick Saved: $_loadedDialoguePath', FlxColor.LIME);
				FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
				return;
			}
			catch (e:Dynamic)
			{
				showStatus('Save failed: $e', FlxColor.RED);
			}
		}
		#end
		saveDialogue();
	}

	function saveDialogue()
	{
		if (_file != null) return;
		var data:String = haxe.Json.stringify(dialogueFile, "\t");
		if (data.length > 0)
		{
			_fileMode = 2;
			_file = new FileReference();
			_file.addEventListener(#if desktop Event.SELECT #else Event.COMPLETE #end, onDialogueSaveComplete);
			_file.addEventListener(Event.CANCEL, onFileCancel);
			_file.addEventListener(IOErrorEvent.IO_ERROR, onFileError);
			_file.save(data, "dialogue.json");
		}
	}

	function onDialogueSaveComplete(_):Void
	{
		#if sys
		@:privateAccess
		if (_file != null && _file.__path != null) _loadedDialoguePath = _file.__path;
		#end
		cleanupFileRef();
		dialogueUnsaved = false;
		showStatus('Dialogue saved!', FlxColor.LIME);
	}

	function loadPortraitDialog():Void
	{
		if (_file != null) return;
		var jsonFilter:FileFilter = new FileFilter('JSON', 'json');
		_fileMode = 3;
		_file = new FileReference();
		_file.addEventListener(#if desktop Event.SELECT #else Event.COMPLETE #end, onPortraitLoadComplete);
		_file.addEventListener(Event.CANCEL, onFileCancel);
		_file.addEventListener(IOErrorEvent.IO_ERROR, onFileError);
		_file.browse([#if !mac jsonFilter #end]);
	}

	function onPortraitLoadComplete(_):Void
	{
		if (_file == null) return;
		#if sys
		var fullPath:String = null;
		var name:String = _file.name;
		@:privateAccess
		if (_file.__path != null) fullPath = _file.__path;
		cleanupFileRef();

		if (fullPath != null)
		{
			var rawJson:String = File.getContent(fullPath);
			if (rawJson != null)
			{
				var loadedChar:DialogueCharacterFile = cast Json.parse(rawJson);
				if (loadedChar != null && loadedChar.dialogue_pos != null)
				{
					var cutName:String = name.substr(0, name.length - 5);
					character.jsonFile = loadedChar;
					curPortraitName = cutName;
					_loadedPortraitPath = fullPath;
					portraitUnsaved = false;
					undoStack = [];
					redoStack = [];
					reloadCharacter();
					syncPortraitUI();
					updateTextBox();
					daText.resetDialogue();
					showStatus('Loaded portrait: $cutName', FlxColor.LIME);
					return;
				}
			}
		}
		showStatus('Invalid portrait JSON!', FlxColor.RED);
		#else
		cleanupFileRef();
		#end
	}

	function resolvePortraitSaveName():String
	{
		if (curPortraitName != null && curPortraitName.trim().length > 0)
			return curPortraitName.trim();
		var splitted:Array<String> = imageInputText.text.trim().split('_');
		return splitted[0].toLowerCase().replace(' ', '');
	}

	function quickSavePortrait():Void
	{
		#if sys
		var name:String = resolvePortraitSaveName();
		var data:String = PsychJsonPrinter.print(character.jsonFile, ['position', 'loop_offsets', 'idle_offsets']);
		if (name.length == 0 || data.length == 0) return;

		var savePath:String = (_loadedPortraitPath != null && FileSystem.exists(_loadedPortraitPath)) ? _loadedPortraitPath : null;
		var rel:String = 'images/dialogue/$name.json';
		#if MODS_ALLOWED
		if (savePath == null)
		{
			var modPath:String = Paths.modFolders(rel);
			if (FileSystem.exists(modPath)) savePath = modPath;
		}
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
				_loadedPortraitPath = savePath;
				portraitUnsaved = false;
				var list = scanDialoguePortraits();
				if (portraitDropDown != null) portraitDropDown.list = list;
				if (portPresetDropDown != null) portPresetDropDown.list = list.copy();
				showStatus('Quick Saved Portrait: $savePath', FlxColor.LIME);
				FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
				return;
			}
			catch (e:Dynamic)
			{
				showStatus('Save failed: $e', FlxColor.RED);
			}
		}
		#end
		savePortraitDialog();
	}

	function savePortraitDialog():Void
	{
		if (_file != null) return;
		var data:String = PsychJsonPrinter.print(character.jsonFile, ['position', 'loop_offsets', 'idle_offsets']);
		if (data.length > 0)
		{
			_fileMode = 4;
			_file = new FileReference();
			_file.addEventListener(#if desktop Event.SELECT #else Event.COMPLETE #end, onPortraitSaveComplete);
			_file.addEventListener(Event.CANCEL, onFileCancel);
			_file.addEventListener(IOErrorEvent.IO_ERROR, onFileError);
			_file.save(data, resolvePortraitSaveName() + ".json");
		}
	}

	function onPortraitSaveComplete(_):Void
	{
		#if sys
		@:privateAccess
		if (_file != null && _file.__path != null) _loadedPortraitPath = _file.__path;
		#end
		cleanupFileRef();
		portraitUnsaved = false;
		var list = scanDialoguePortraits();
		if (portraitDropDown != null) portraitDropDown.list = list;
		if (portPresetDropDown != null) portPresetDropDown.list = list.copy();
		showStatus('Portrait saved!', FlxColor.LIME);
	}

	function onFileCancel(_):Void
	{
		cleanupFileRef();
	}

	function onFileError(_):Void
	{
		cleanupFileRef();
		showStatus('File operation failed!', FlxColor.RED);
	}
}