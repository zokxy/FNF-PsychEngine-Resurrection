package states.editors;

import flixel.graphics.FlxGraphic;

import flixel.system.debug.interaction.tools.Pointer.GraphicCursorCross;
import flixel.util.FlxDestroyUtil;

import openfl.net.FileReference;
import openfl.events.Event;
import openfl.events.IOErrorEvent;
import openfl.utils.Assets;

import objects.Character;
import objects.HealthIcon;
import objects.Bar;

import states.editors.content.Prompt;
import states.editors.content.PsychJsonPrinter;

typedef EditorUndo = {
	var type:Int;
	var anim:String;
	var oldX:Float;
	var oldY:Float;
	var newX:Float;
	var newY:Float;
}

class CharacterEditorState extends MusicBeatState implements PsychUIEventHandler.PsychUIEvent
{
	static inline var UNDO_OFFSET:Int = 0;
	static inline var UNDO_CHAR_POS:Int = 1;
	static inline var UNDO_CAM_POS:Int = 2;

	var character:Character;
	var ghost:FlxSprite;
	var animateGhost:FlxAnimate;
	var animateGhostImage:String;
	var cameraFollowPointer:FlxSprite;
	var isAnimateSprite:Bool = false;

	var silhouettes:FlxSpriteGroup;
	var dadPosition:FlxPoint = FlxPoint.get();
	var bfPosition:FlxPoint = FlxPoint.get();

	var helpBg:FlxSprite;
	var helpTexts:FlxSpriteGroup;
	var cameraZoomText:FlxText;
	var frameAdvanceText:FlxText;
	var statusTxt:FlxText;
	var statusTimer:Float = 0;

	var healthBar:Bar;
	var healthIcon:HealthIcon;

	var copiedOffset:Array<Float> = [0, 0];
	var _char:String = null;
	var _goToPlayState:Bool = true;

	var anims:Array<AnimArray> = [];
	var animsTxt:FlxText;
	var curAnim:Int = 0;

	private var camEditor:FlxCamera;
	private var camHUD:FlxCamera;

	var UI_box:PsychUIBox;
	var UI_characterbox:PsychUIBox;
	var uiHidden:Bool = false;

	var unsavedProgress:Bool = false;
	var selectedFormat:FlxTextFormat = new FlxTextFormat(FlxColor.LIME);

	var _uiMouse:FlxPoint = FlxPoint.get();
	var _worldMouse:FlxPoint = FlxPoint.get();
	var _tmpPoint:FlxPoint = FlxPoint.get();
	var _prevUiX:Float = 0;
	var _prevUiY:Float = 0;
	var _ignoreMouseThisFrame:Bool = false;

	var _isPanning:Bool = false;
	var _isDraggingOffset:Bool = false;
	var _dragAccX:Float = 0;
	var _dragAccY:Float = 0;
	var _dragStartOffX:Float = 0;
	var _dragStartOffY:Float = 0;
	var _dragAnimName:String = '';

	var _isDraggingCamPointer:Bool = false;
	var _camDragOffX:Float = 0;
	var _camDragOffY:Float = 0;
	var _camDragStartX:Float = 0;
	var _camDragStartY:Float = 0;

	var _isDraggingCharPos:Bool = false;
	var _charDragMouseX:Float = 0;
	var _charDragMouseY:Float = 0;
	var _charDragStartX:Float = 0;
	var _charDragStartY:Float = 0;

	var _arrowDragging:Bool = false;
	var _arrowStartOffX:Float = 0;
	var _arrowStartOffY:Float = 0;
	var _arrowAnimName:String = '';

	var undoStack:Array<EditorUndo> = [];
	var redoStack:Array<EditorUndo> = [];

	public function new(char:String = null, goToPlayState:Bool = true)
	{
		this._char = char;
		this._goToPlayState = goToPlayState;
		if(this._char == null) this._char = Character.DEFAULT_CHARACTER;

		super();
	}

	override function create()
	{
		Paths.clearStoredMemory();
		Paths.clearUnusedMemory();

		if(FlxG.sound.music != null) FlxG.sound.music.stop();
		camEditor = initPsychCamera();

		camHUD = new FlxCamera();
		camHUD.bgColor.alpha = 0;
		FlxG.cameras.add(camHUD, false);

		loadBG();

		silhouettes = new FlxSpriteGroup();
		add(silhouettes);

		var dad:FlxSprite = new FlxSprite(dadPosition.x, dadPosition.y).loadGraphic(Paths.image('editors/silhouetteDad'));
		dad.antialiasing = ClientPrefs.data.antialiasing;
		dad.active = false;
		dad.offset.set(-4, 1);
		silhouettes.add(dad);

		var boyfriend:FlxSprite = new FlxSprite(bfPosition.x, bfPosition.y + 350).loadGraphic(Paths.image('editors/silhouetteBF'));
		boyfriend.antialiasing = ClientPrefs.data.antialiasing;
		boyfriend.active = false;
		boyfriend.offset.set(-6, 2);
		silhouettes.add(boyfriend);

		silhouettes.alpha = 0.25;

		ghost = new FlxSprite();
		ghost.visible = false;
		ghost.alpha = ghostAlpha;
		add(ghost);

		animsTxt = new FlxText(10, 32, 0, '');
		animsTxt.wordWrap = false;
		animsTxt.setFormat(null, 16, FlxColor.WHITE, LEFT, OUTLINE_FAST, FlxColor.BLACK);
		animsTxt.scrollFactor.set();
		animsTxt.borderSize = 1;
		animsTxt.cameras = [camHUD];

		addCharacter();

		cameraFollowPointer = new FlxSprite().loadGraphic(FlxGraphic.fromClass(GraphicCursorCross));
		cameraFollowPointer.setGraphicSize(40, 40);
		cameraFollowPointer.updateHitbox();

		healthBar = new Bar(30, FlxG.height - 75);
		healthBar.scrollFactor.set();
		healthBar.cameras = [camHUD];

		healthIcon = new HealthIcon(character.healthIcon, false, false);
		healthIcon.y = FlxG.height - 150;
		healthIcon.cameras = [camHUD];

		add(cameraFollowPointer);
		add(healthBar);
		add(healthIcon);
		add(animsTxt);

		statusTxt = new FlxText(10, FlxG.height - 26, 700, '', 16);
		statusTxt.setFormat(null, 16, FlxColor.YELLOW, LEFT, OUTLINE_FAST, FlxColor.BLACK);
		statusTxt.scrollFactor.set();
		statusTxt.borderSize = 1;
		statusTxt.cameras = [camHUD];
		statusTxt.active = false;
		add(statusTxt);

		var tipText:FlxText = new FlxText(FlxG.width - 360, FlxG.height - 24, 350, "F1: Help | Ctrl+S: Quick Save | G: Ghost", 16);
		tipText.cameras = [camHUD];
		tipText.setFormat(null, 14, FlxColor.WHITE, RIGHT, OUTLINE_FAST, FlxColor.BLACK);
		tipText.borderColor = FlxColor.BLACK;
		tipText.scrollFactor.set();
		tipText.borderSize = 1;
		tipText.active = false;
		add(tipText);

		cameraZoomText = new FlxText(0, 50, 200, 'Zoom: 1x');
		cameraZoomText.setFormat(null, 16, FlxColor.WHITE, CENTER, OUTLINE_FAST, FlxColor.BLACK);
		cameraZoomText.scrollFactor.set();
		cameraZoomText.borderSize = 1;
		cameraZoomText.screenCenter(X);
		cameraZoomText.cameras = [camHUD];
		add(cameraZoomText);

		frameAdvanceText = new FlxText(0, 75, 380, '');
		frameAdvanceText.setFormat(null, 16, FlxColor.WHITE, CENTER, OUTLINE_FAST, FlxColor.BLACK);
		frameAdvanceText.scrollFactor.set();
		frameAdvanceText.borderSize = 1;
		frameAdvanceText.screenCenter(X);
		frameAdvanceText.cameras = [camHUD];
		add(frameAdvanceText);

		addHelpScreen();
		FlxG.mouse.visible = true;
		FlxG.camera.zoom = 1;

		makeUIMenu();

		syncAnimFields();
		updatePointerPos();
		updateHealthBar();
		character.finishAnimation();

		if(ClientPrefs.data.cacheOnGPU) Paths.clearUnusedMemory();

		super.create();
	}

	override function destroy()
	{
		ClientPrefs.toggleVolumeKeys(true);
		cleanupFileRef();
		_uiMouse.put();
		_worldMouse.put();
		_tmpPoint.put();
		dadPosition.put();
		bfPosition.put();
		super.destroy();
	}

	function showStatus(msg:String, color:FlxColor = FlxColor.YELLOW)
	{
		if(statusTxt == null) return;
		statusTxt.text = msg;
		statusTxt.color = color;
		statusTxt.alpha = 1;
		statusTimer = 2.8;
	}

	function addHelpScreen()
	{
		var str:Array<String> = [
			"CAMERA",
			"Mouse Wheel / E, Q - Zoom In/Out",
			"Middle Click Drag / I, J, K, L - Pan Camera",
			"F - Focus on Character | R - Reset Zoom & Focus",
			"Left Click Drag on Crosshair - Move Camera Offset",
			"",
			"CHARACTER & OFFSETS",
			"Right Click Drag / Arrow Keys - Move Current Offset",
			"Alt + Left Click Drag - Move Character Position",
			"Click Animation List / W, S - Select Animation",
			"Space - Replay | P - Pause/Resume | A, D - Frame Step",
			"Ctrl+C / Ctrl+V / Ctrl+R - Copy / Paste / Reset Offset",
			"Ctrl+Z / Ctrl+Y - Undo / Redo (Offset / Pos / Cam)",
			"",
			"TOOLS & SAVE",
			"Ctrl+S - Quick Save | Ctrl+Shift+S - Save As",
			"G - Make Ghost | Shift+G - Toggle Ghost",
			"H - Toggle UI | F12 - Toggle Silhouettes",
			"Hold Shift (Faster) / Ctrl (Finer)"
		];

		helpBg = new FlxSprite().makeGraphic(1, 1, FlxColor.BLACK);
		helpBg.scale.set(FlxG.width, FlxG.height);
		helpBg.updateHitbox();
		helpBg.alpha = 0.65;
		helpBg.cameras = [camHUD];
		helpBg.active = helpBg.visible = false;
		add(helpBg);

		helpTexts = new FlxSpriteGroup();
		helpTexts.cameras = [camHUD];
		for (i => txt in str)
		{
			if(txt.length < 1) continue;

			var isHeader:Bool = (txt == "CAMERA" || txt == "CHARACTER & OFFSETS" || txt == "TOOLS & SAVE");
			var helpText:FlxText = new FlxText(0, 0, 720, txt, isHeader ? 18 : 15);
			helpText.setFormat(null, isHeader ? 18 : 15, isHeader ? FlxColor.YELLOW : FlxColor.WHITE, CENTER, OUTLINE_FAST, FlxColor.BLACK);
			helpText.borderColor = FlxColor.BLACK;
			helpText.scrollFactor.set();
			helpText.borderSize = 1;
			helpText.screenCenter();
			helpText.y += ((i - str.length / 2) * 28) + 14;
			helpText.active = false;
			helpTexts.add(helpText);
		}
		helpTexts.active = helpTexts.visible = false;
		add(helpTexts);
	}

	function addCharacter(reload:Bool = false)
	{
		var pos:Int = -1;
		if(character != null)
		{
			pos = members.indexOf(character);
			remove(character);
			character.destroy();
		}

		var isPlayer = (reload ? character.isPlayer : !predictCharacterIsNotPlayer(_char));
		character = new Character(0, 0, _char, isPlayer);
		if(!reload && character.editorIsPlayer != null && isPlayer != character.editorIsPlayer)
		{
			character.isPlayer = !character.isPlayer;
			character.flipX = (character.originalFlipX != character.isPlayer);
			if(check_player != null) check_player.checked = character.isPlayer;
		}
		character.debugMode = true;
		character.missingCharacter = false;

		if(pos > -1) insert(pos, character);
		else add(character);

		if(!reload)
		{
			undoStack = [];
			redoStack = [];
			unsavedProgress = false;
			if(ghost != null) ghost.visible = false;
			if(animateGhost != null) animateGhost.visible = false;
			updateGhostToggleLabel();
		}

		updateCharacterPositions();
		reloadAnimList();
		if(healthBar != null && healthIcon != null) updateHealthBar();
	}

	function makeUIMenu()
	{
		UI_box = new PsychUIBox(FlxG.width - 275, 25, 250, 145, ['Ghost', 'Settings']);
		UI_box.scrollFactor.set();
		UI_box.cameras = [camHUD];

		UI_characterbox = new PsychUIBox(UI_box.x - 100, UI_box.y + UI_box.height + 10, 350, 280, ['Animations', 'Character']);
		UI_characterbox.scrollFactor.set();
		UI_characterbox.cameras = [camHUD];
		add(UI_characterbox);
		add(UI_box);

		addGhostUI();
		addSettingsUI();
		addAnimationsUI();
		addCharacterUI();

		UI_box.selectedName = 'Settings';
		UI_characterbox.selectedName = 'Character';
	}

	var ghostAlpha:Float = 0.6;
	var toggleGhostButton:PsychUIButton;

	inline function isGhostVisible():Bool
	{
		return (ghost != null && ghost.visible) || (animateGhost != null && animateGhost.visible);
	}

	function updateGhostToggleLabel():Void
	{
		if(toggleGhostButton != null)
			toggleGhostButton.text.text = isGhostVisible() ? "Hide Ghost" : "Show Ghost";
	}

	function makeGhost():Void
	{
		if(character == null || character.isAnimationNull()) return;

		var myAnim = anims[curAnim];
		if(!character.isAnimateAtlas)
		{
			ghost.loadGraphic(character.graphic);
			ghost.frames.frames = character.frames.frames;
			ghost.animation.copyFrom(character.animation);
			ghost.animation.play(character.animation.curAnim.name, true, false, character.animation.curAnim.curFrame);
			ghost.animation.pause();
		}
		else if(myAnim != null)
		{
			if(animateGhost == null)
			{
				animateGhost = new FlxAnimate(ghost.x, ghost.y);
				animateGhost.showPivot = false;
				insert(members.indexOf(ghost), animateGhost);
				animateGhost.active = false;
			}

			if(animateGhostImage != character.imageFile)
				Paths.loadAnimateAtlas(animateGhost, character.imageFile);

			if(myAnim.indices != null && myAnim.indices.length > 0)
				animateGhost.anim.addBySymbolIndices('anim', myAnim.name, myAnim.indices, 0, false);
			else
				animateGhost.anim.addBySymbol('anim', myAnim.name, 0, false);

			animateGhost.anim.play('anim', true, false, character.atlas.anim.curFrame);
			animateGhost.anim.pause();

			animateGhostImage = character.imageFile;
			animateGhost.stableFlip = character.stableFlip;
			animateGhost.resetFlipBounds();
		}

		var spr:FlxSprite = !character.isAnimateAtlas ? ghost : animateGhost;
		if(spr != null)
		{
			spr.setPosition(character.x, character.y);
			spr.antialiasing = character.antialiasing;
			spr.flipX = character.flipX;
			spr.alpha = ghostAlpha;

			spr.scale.set(character.scale.x, character.scale.y);
			spr.updateHitbox();

			spr.offset.set(character.offset.x, character.offset.y);
			spr.visible = true;

			var otherSpr:FlxSprite = (spr == animateGhost) ? ghost : animateGhost;
			if(otherSpr != null) otherSpr.visible = false;
		}
		updateGhostToggleLabel();
		showStatus('Ghost set: ' + (myAnim != null ? myAnim.anim : ''));
	}

	function toggleGhost():Void
	{
		var activeSpr:FlxSprite = (character != null && character.isAnimateAtlas) ? animateGhost : ghost;
		if(activeSpr == null || (!character.isAnimateAtlas && activeSpr.graphic == null))
		{
			makeGhost();
			return;
		}
		activeSpr.visible = !activeSpr.visible;
		updateGhostToggleLabel();
		showStatus(activeSpr.visible ? 'Ghost shown' : 'Ghost hidden');
	}

	function addGhostUI()
	{
		var tab_group = UI_box.getTab('Ghost').menu;

		var makeGhostButton:PsychUIButton = new PsychUIButton(12, 12, "Make Ghost (G)", makeGhost, 108);
		toggleGhostButton = new PsychUIButton(128, 12, "Show Ghost", toggleGhost, 108);

		var highlightGhost:PsychUICheckBox = new PsychUICheckBox(12, 42, "Highlight Ghost", 120);
		highlightGhost.onClick = function()
		{
			var value = highlightGhost.checked ? 125 : 0;
			ghost.colorTransform.redOffset = value;
			ghost.colorTransform.greenOffset = value;
			ghost.colorTransform.blueOffset = value;
			if(animateGhost != null)
			{
				animateGhost.colorTransform.redOffset = value;
				animateGhost.colorTransform.greenOffset = value;
				animateGhost.colorTransform.blueOffset = value;
			}
		};

		var ghostAlphaSlider:PsychUISlider = new PsychUISlider(12, 68, function(v:Float)
		{
			ghostAlpha = v;
			ghost.alpha = ghostAlpha;
			if(animateGhost != null) animateGhost.alpha = ghostAlpha;
		}, ghostAlpha, 0, 1);
		ghostAlphaSlider.label = 'Opacity:';

		tab_group.add(makeGhostButton);
		tab_group.add(toggleGhostButton);
		tab_group.add(highlightGhost);
		tab_group.add(ghostAlphaSlider);
	}

	var check_player:PsychUICheckBox;
	var charDropDown:PsychUIDropDownMenu;
	function addSettingsUI()
	{
		var tab_group = UI_box.getTab('Settings').menu;

		check_player = new PsychUICheckBox(10, 65, "Playable Character", 110);
		check_player.checked = character.isPlayer;
		check_player.onClick = function()
		{
			character.isPlayer = !character.isPlayer;
			character.flipX = !character.flipX;
			updateCharacterPositions();
			updatePointerPos(false);
		};

		var reloadCharacter:PsychUIButton = new PsychUIButton(140, 20, "Reload Char", function()
		{
			addCharacter(true);
			updatePointerPos();
			reloadCharacterOptions();
			reloadCharacterDropDown();
			showStatus('Reloaded: $_char');
		});

		var templateCharacter:PsychUIButton = new PsychUIButton(140, 50, "Load Template", function()
		{
			final _template:CharacterFile =
			{
				animations: [
					newAnim('idle', 'BF idle dance'),
					newAnim('singLEFT', 'BF NOTE LEFT0'),
					newAnim('singDOWN', 'BF NOTE DOWN0'),
					newAnim('singUP', 'BF NOTE UP0'),
					newAnim('singRIGHT', 'BF NOTE RIGHT0')
				],
				no_antialiasing: false,
				flip_x: false,
				healthicon: 'face',
				image: 'characters/BOYFRIEND',
				sing_duration: 4,
				scale: 1,
				healthbar_colors: [161, 161, 161],
				camera_position: [0, 0],
				position: [0, 0],
				vocals_file: null
			};

			character.loadCharacterFile(_template);
			character.missingCharacter = false;
			character.color = FlxColor.WHITE;
			character.alpha = 1;
			undoStack = [];
			redoStack = [];
			reloadAnimList();
			reloadCharacterOptions();
			updateCharacterPositions();
			updatePointerPos();
			reloadCharacterDropDown();
			updateHealthBar();
			showStatus('Loaded template');
		});
		templateCharacter.normalStyle.bgColor = FlxColor.RED;
		templateCharacter.normalStyle.textColor = FlxColor.WHITE;

		charDropDown = new PsychUIDropDownMenu(10, 30, [''], function(index:Int, intended:String)
		{
			if(intended == null || intended.length < 1) return;

			var characterPath:String = 'characters/$intended.json';
			var path:String = Paths.getPath(characterPath, TEXT, null, true);
			#if MODS_ALLOWED
			if (FileSystem.exists(path))
			#else
			if (Assets.exists(path))
			#end
			{
				_char = intended;
				check_player.checked = character.isPlayer;
				addCharacter();
				reloadCharacterOptions();
				reloadCharacterDropDown();
				updatePointerPos();
				showStatus('Loaded: $_char');
			}
			else
			{
				reloadCharacterDropDown();
				FlxG.sound.play(Paths.sound('cancelMenu'));
			}
		});
		reloadCharacterDropDown();
		charDropDown.selectedLabel = _char;

		tab_group.add(new FlxText(charDropDown.x, charDropDown.y - 18, 80, 'Character:'));
		tab_group.add(check_player);
		tab_group.add(reloadCharacter);
		tab_group.add(templateCharacter);
		tab_group.add(charDropDown);
	}

	var animationDropDown:PsychUIDropDownMenu;
	var animationInputText:PsychUIInputText;
	var animationNameInputText:PsychUIInputText;
	var animationIndicesInputText:PsychUIInputText;
	var animationFramerate:PsychUINumericStepper;
	var animationLoopCheckBox:PsychUICheckBox;
	function addAnimationsUI()
	{
		var tab_group = UI_characterbox.getTab('Animations').menu;

		animationInputText = new PsychUIInputText(15, 85, 80, '', 8);
		animationNameInputText = new PsychUIInputText(animationInputText.x, animationInputText.y + 35, 150, '', 8);
		animationIndicesInputText = new PsychUIInputText(animationNameInputText.x, animationNameInputText.y + 40, 250, '', 8);
		animationFramerate = new PsychUINumericStepper(animationInputText.x + 170, animationInputText.y, 1, 24, 0, 240, 0);
		animationLoopCheckBox = new PsychUICheckBox(animationNameInputText.x + 170, animationNameInputText.y - 1, "Should it Loop?", 100);

		animationDropDown = new PsychUIDropDownMenu(15, animationInputText.y - 55, [''], function(selectedAnimation:Int, pressed:String) {
			if(selectedAnimation < 0 || selectedAnimation >= character.animationsArray.length) return;
			selectAnimation(selectedAnimation);
		});

		var addUpdateButton:PsychUIButton = new PsychUIButton(70, animationIndicesInputText.y + 60, "Add/Update", function() {
			var animKey:String = animationInputText.text.trim();
			if(animKey.length == 0)
			{
				showStatus('Animation name cannot be empty!', FlxColor.RED);
				return;
			}

			var indicesText:String = animationIndicesInputText.text.trim();
			var indices:Array<Int> = [];
			if(indicesText.length > 0)
			{
				var indicesStr:Array<String> = indicesText.split(',');
				for (ind in indicesStr)
				{
					var trimmed:String = ind.trim();
					if(trimmed.contains('-'))
					{
						var splitIndices:Array<String> = trimmed.split('-');
						var indexStart:Null<Int> = Std.parseInt(splitIndices[0].trim());
						if(indexStart == null || indexStart < 0) indexStart = 0;

						var indexEnd:Null<Int> = Std.parseInt(splitIndices[1].trim());
						if(indexEnd == null || indexEnd < indexStart) indexEnd = indexStart;

						for (index in indexStart...indexEnd + 1)
							indices.push(index);
					}
					else
					{
						var index:Null<Int> = Std.parseInt(trimmed);
						if(index != null && index > -1)
							indices.push(index);
					}
				}
			}

			var replaceIdx:Int = -1;
			var lastOffsets:Array<Int> = [0, 0];
			for (i in 0...character.animationsArray.length)
			{
				var anim = character.animationsArray[i];
				if(animKey == anim.anim)
				{
					replaceIdx = i;
					lastOffsets = anim.offsets;
					if(character.hasAnimation(animKey))
					{
						if(!character.isAnimateAtlas) character.animation.remove(animKey);
						else @:privateAccess character.atlas.anim.animsMap.remove(animKey);
					}
					break;
				}
			}

			var addedAnim:AnimArray = newAnim(animKey, animationNameInputText.text);
			addedAnim.fps = Math.round(animationFramerate.value);
			addedAnim.loop = animationLoopCheckBox.checked;
			addedAnim.indices = indices;
			addedAnim.offsets = lastOffsets;
			addAnimation(addedAnim.anim, addedAnim.name, addedAnim.fps, addedAnim.loop, addedAnim.indices);
			character.addOffset(addedAnim.anim, lastOffsets[0], lastOffsets[1]);

			if(replaceIdx >= 0)
				character.animationsArray[replaceIdx] = addedAnim;
			else
				character.animationsArray.push(addedAnim);

			var targetIdx:Int = replaceIdx >= 0 ? replaceIdx : character.animationsArray.length - 1;
			reloadAnimList(targetIdx);
			unsavedProgress = true;
			showStatus((replaceIdx >= 0 ? 'Updated: ' : 'Added: ') + addedAnim.anim);
		});

		var removeButton:PsychUIButton = new PsychUIButton(180, animationIndicesInputText.y + 60, "Remove", function() {
			var animKey:String = animationInputText.text.trim();
			for (anim in character.animationsArray)
				if(animKey == anim.anim)
				{
					if(character.hasAnimation(anim.anim))
					{
						if(!character.isAnimateAtlas) character.animation.remove(anim.anim);
						else @:privateAccess character.atlas.anim.animsMap.remove(anim.anim);
					}
					character.animOffsets.remove(anim.anim);
					character.animationsArray.remove(anim);

					var nextIdx:Int = character.animationsArray.length > 0 ? FlxMath.wrap(curAnim, 0, character.animationsArray.length - 1) : 0;
					reloadAnimList(nextIdx);
					unsavedProgress = true;
					showStatus('Removed: ' + animKey);
					break;
				}
		});
		reloadAnimList();

		tab_group.add(new FlxText(animationDropDown.x, animationDropDown.y - 18, 100, 'Animations:'));
		tab_group.add(new FlxText(animationInputText.x, animationInputText.y - 18, 100, 'Animation name:'));
		tab_group.add(new FlxText(animationFramerate.x, animationFramerate.y - 18, 100, 'Framerate:'));
		tab_group.add(new FlxText(animationNameInputText.x, animationNameInputText.y - 18, 150, 'Animation Symbol Name/Tag:'));
		tab_group.add(new FlxText(animationIndicesInputText.x, animationIndicesInputText.y - 18, 170, 'ADVANCED - Animation Indices:'));

		tab_group.add(animationInputText);
		tab_group.add(animationNameInputText);
		tab_group.add(animationIndicesInputText);
		tab_group.add(animationFramerate);
		tab_group.add(animationLoopCheckBox);
		tab_group.add(addUpdateButton);
		tab_group.add(removeButton);
		tab_group.add(animationDropDown);
	}

	var imageInputText:PsychUIInputText;
	var healthIconInputText:PsychUIInputText;
	var vocalsInputText:PsychUIInputText;

	var singDurationStepper:PsychUINumericStepper;
	var scaleStepper:PsychUINumericStepper;
	var positionXStepper:PsychUINumericStepper;
	var positionYStepper:PsychUINumericStepper;
	var positionCameraXStepper:PsychUINumericStepper;
	var positionCameraYStepper:PsychUINumericStepper;

	var flipXCheckBox:PsychUICheckBox;
	var noAntialiasingCheckBox:PsychUICheckBox;
	var stableFlipCheckBox:PsychUICheckBox;

	var healthColorStepperR:PsychUINumericStepper;
	var healthColorStepperG:PsychUINumericStepper;
	var healthColorStepperB:PsychUINumericStepper;
	function addCharacterUI()
	{
		var tab_group = UI_characterbox.getTab('Character').menu;

		imageInputText = new PsychUIInputText(15, 30, 200, character.imageFile, 8);
		var reloadImage:PsychUIButton = new PsychUIButton(imageInputText.x + 210, imageInputText.y - 3, "Reload Image", function()
		{
			character.imageFile = imageInputText.text.trim();
			reloadCharacterImage();
		});

		var decideIconColor:PsychUIButton = new PsychUIButton(reloadImage.x, reloadImage.y + 30, "Get Icon Color", function()
		{
			var coolColor:FlxColor = FlxColor.fromInt(CoolUtil.dominantColor(healthIcon));
			character.healthColorArray[0] = coolColor.red;
			character.healthColorArray[1] = coolColor.green;
			character.healthColorArray[2] = coolColor.blue;
			updateHealthBar();
			unsavedProgress = true;
		});

		healthIconInputText = new PsychUIInputText(15, imageInputText.y + 35, 75, healthIcon.getCharacter(), 8);
		vocalsInputText = new PsychUIInputText(15, healthIconInputText.y + 35, 75, character.vocalsFile != null ? character.vocalsFile : '', 8);

		singDurationStepper = new PsychUINumericStepper(15, vocalsInputText.y + 45, 0.1, character.singDuration, 0, 999, 1);
		scaleStepper = new PsychUINumericStepper(15, singDurationStepper.y + 40, 0.1, character.jsonScale, 0.05, 10, 2);

		flipXCheckBox = new PsychUICheckBox(singDurationStepper.x + 80, singDurationStepper.y, "Flip X", 50);
		flipXCheckBox.checked = character.originalFlipX;
		flipXCheckBox.onClick = function() {
			character.originalFlipX = !character.originalFlipX;
			character.flipX = (character.originalFlipX != character.isPlayer);
		};

		noAntialiasingCheckBox = new PsychUICheckBox(flipXCheckBox.x, flipXCheckBox.y + 40, "No Antialiasing", 80);
		noAntialiasingCheckBox.checked = character.noAntialiasing;
		noAntialiasingCheckBox.onClick = function() {
			character.antialiasing = false;
			if(!noAntialiasingCheckBox.checked && ClientPrefs.data.antialiasing) {
				character.antialiasing = true;
			}
			character.noAntialiasing = noAntialiasingCheckBox.checked;
		};

		stableFlipCheckBox = new PsychUICheckBox(reloadImage.x, vocalsInputText.y, "Stable Flip", 80);
		stableFlipCheckBox.checked = character.stableFlip;
		stableFlipCheckBox.onClick = function() {
			character.stableFlip = stableFlipCheckBox.checked;
			if (character.atlas != null)
			{
				character.atlas.stableFlip = character.stableFlip;
				character.atlas.resetFlipBounds();
			}
			if (animateGhost != null)
			{
				animateGhost.stableFlip = character.stableFlip;
				animateGhost.resetFlipBounds();
			}
		};

		positionXStepper = new PsychUINumericStepper(flipXCheckBox.x + 110, flipXCheckBox.y, 10, character.positionArray[0], -9000, 9000, 0);
		positionYStepper = new PsychUINumericStepper(positionXStepper.x + 70, positionXStepper.y, 10, character.positionArray[1], -9000, 9000, 0);

		positionCameraXStepper = new PsychUINumericStepper(positionXStepper.x, positionXStepper.y + 40, 10, character.cameraPosition[0], -9000, 9000, 0);
		positionCameraYStepper = new PsychUINumericStepper(positionYStepper.x, positionYStepper.y + 40, 10, character.cameraPosition[1], -9000, 9000, 0);

		var saveCharacterButton:PsychUIButton = new PsychUIButton(reloadImage.x, noAntialiasingCheckBox.y + 40, "Save Character", function() {
			saveCharacter();
		});

		healthColorStepperR = new PsychUINumericStepper(singDurationStepper.x, saveCharacterButton.y, 20, character.healthColorArray[0], 0, 255, 0);
		healthColorStepperG = new PsychUINumericStepper(singDurationStepper.x + 65, saveCharacterButton.y, 20, character.healthColorArray[1], 0, 255, 0);
		healthColorStepperB = new PsychUINumericStepper(singDurationStepper.x + 130, saveCharacterButton.y, 20, character.healthColorArray[2], 0, 255, 0);

		tab_group.add(new FlxText(15, imageInputText.y - 18, 100, 'Image file name:'));
		tab_group.add(new FlxText(15, healthIconInputText.y - 18, 100, 'Health icon name:'));
		tab_group.add(new FlxText(15, vocalsInputText.y - 18, 100, 'Vocals File Postfix:'));
		tab_group.add(new FlxText(15, singDurationStepper.y - 18, 120, 'Sing Animation length:'));
		tab_group.add(new FlxText(15, scaleStepper.y - 18, 100, 'Scale:'));
		tab_group.add(new FlxText(positionXStepper.x, positionXStepper.y - 18, 100, 'Character X/Y:'));
		tab_group.add(new FlxText(positionCameraXStepper.x, positionCameraXStepper.y - 18, 100, 'Camera X/Y:'));
		tab_group.add(new FlxText(healthColorStepperR.x, healthColorStepperR.y - 18, 100, 'Health Bar R/G/B:'));
		tab_group.add(imageInputText);
		tab_group.add(reloadImage);
		tab_group.add(decideIconColor);
		tab_group.add(healthIconInputText);
		tab_group.add(vocalsInputText);
		tab_group.add(singDurationStepper);
		tab_group.add(scaleStepper);
		tab_group.add(flipXCheckBox);
		tab_group.add(noAntialiasingCheckBox);
		tab_group.add(stableFlipCheckBox);
		tab_group.add(positionXStepper);
		tab_group.add(positionYStepper);
		tab_group.add(positionCameraXStepper);
		tab_group.add(positionCameraYStepper);
		tab_group.add(healthColorStepperR);
		tab_group.add(healthColorStepperG);
		tab_group.add(healthColorStepperB);
		tab_group.add(saveCharacterButton);
	}

	public function UIEvent(id:String, sender:Dynamic)
	{
		if(id == PsychUIButton.CLICK_EVENT || id == PsychUIDropDownMenu.CLICK_EVENT || id == PsychUIBox.CLICK_EVENT || id == PsychUICheckBox.CLICK_EVENT)
			_ignoreMouseThisFrame = true;

		if(id == PsychUICheckBox.CLICK_EVENT)
			unsavedProgress = true;

		if(id == PsychUIInputText.CHANGE_EVENT)
		{
			if(sender == healthIconInputText) {
				var lastIcon = healthIcon.getCharacter();
				healthIcon.changeIcon(healthIconInputText.text, false);
				character.healthIcon = healthIconInputText.text;
				if(lastIcon != healthIcon.getCharacter()) updatePresence();
				unsavedProgress = true;
			}
			else if(sender == vocalsInputText)
			{
				character.vocalsFile = vocalsInputText.text;
				unsavedProgress = true;
			}
			else if(sender == imageInputText)
			{
				character.imageFile = imageInputText.text;
				unsavedProgress = true;
			}
		}
		else if(id == PsychUINumericStepper.CHANGE_EVENT)
		{
			if (sender == scaleStepper)
			{
				character.jsonScale = sender.value;
				character.scale.set(character.jsonScale, character.jsonScale);
				character.updateHitbox();
				if(anims != null && anims[curAnim] != null)
					character.playAnim(anims[curAnim].anim, true);
				updatePointerPos(false);
				unsavedProgress = true;
			}
			else if(sender == positionXStepper)
			{
				character.positionArray[0] = positionXStepper.value;
				updateCharacterPositions();
				unsavedProgress = true;
			}
			else if(sender == positionYStepper)
			{
				character.positionArray[1] = positionYStepper.value;
				updateCharacterPositions();
				unsavedProgress = true;
			}
			else if(sender == singDurationStepper)
			{
				character.singDuration = singDurationStepper.value;
				unsavedProgress = true;
			}
			else if(sender == positionCameraXStepper)
			{
				character.cameraPosition[0] = positionCameraXStepper.value;
				updatePointerPos(false);
				unsavedProgress = true;
			}
			else if(sender == positionCameraYStepper)
			{
				character.cameraPosition[1] = positionCameraYStepper.value;
				updatePointerPos(false);
				unsavedProgress = true;
			}
			else if(sender == healthColorStepperR)
			{
				character.healthColorArray[0] = Math.round(healthColorStepperR.value);
				updateHealthBar();
				unsavedProgress = true;
			}
			else if(sender == healthColorStepperG)
			{
				character.healthColorArray[1] = Math.round(healthColorStepperG.value);
				updateHealthBar();
				unsavedProgress = true;
			}
			else if(sender == healthColorStepperB)
			{
				character.healthColorArray[2] = Math.round(healthColorStepperB.value);
				updateHealthBar();
				unsavedProgress = true;
			}
		}
	}

	function hasValidAtlas(imagePath:String):Bool
	{
		if (!Paths.fileExists('images/$imagePath.png', IMAGE))
			return false;

		return Paths.fileExists('images/$imagePath.xml', TEXT)
			|| Paths.fileExists('images/$imagePath.json', TEXT)
			|| Paths.fileExists('images/$imagePath.txt', TEXT);
	}

	function reloadCharacterImage()
	{
		var lastAnim:String = character.getAnimationName();
		var animsCopy:Array<AnimArray> = character.animationsArray.copy();
		var imagePath:String = character.imageFile != null ? character.imageFile.trim() : '';

		if (imagePath.length == 0)
		{
			FlxG.sound.play(Paths.sound('cancelMenu'));
			return;
		}

		if (Paths.fileExists('images/$imagePath/Animation.json', TEXT))
		{
			var newAtlas:FlxAnimate = new FlxAnimate();
			newAtlas.stableFlip = character.stableFlip;
			newAtlas.showPivot = false;
			try
			{
				Paths.loadAnimateAtlas(newAtlas, imagePath);
			}
			catch (e:Dynamic)
			{
				FlxG.log.warn('Could not load atlas $imagePath: $e');
				FlxDestroyUtil.destroy(newAtlas);
				FlxG.sound.play(Paths.sound('cancelMenu'));
				showStatus('Failed to load atlas: $imagePath', FlxColor.RED);
				return;
			}

			if (newAtlas.anim == null)
			{
				FlxDestroyUtil.destroy(newAtlas);
				FlxG.sound.play(Paths.sound('cancelMenu'));
				return;
			}

			character.atlas = FlxDestroyUtil.destroy(character.atlas);
			character.atlas = newAtlas;
			character.isAnimateAtlas = true;
		}
		else
		{
			var splitImages:Array<String> = [];
			for (part in imagePath.split(','))
			{
				var trimmed:String = part.trim();
				if (trimmed.length > 0)
					splitImages.push(trimmed);
			}

			if (splitImages.length == 0)
			{
				FlxG.sound.play(Paths.sound('cancelMenu'));
				return;
			}

			for (part in splitImages)
			{
				if (!hasValidAtlas(part))
				{
					FlxG.sound.play(Paths.sound('cancelMenu'));
					showStatus('Image/Atlas not found: $part', FlxColor.RED);
					return;
				}
			}

			var newFrames:flixel.graphics.frames.FlxAtlasFrames = Paths.getMultiAtlas(splitImages);
			if (newFrames == null || newFrames.frames == null || newFrames.frames.length == 0)
			{
				FlxG.sound.play(Paths.sound('cancelMenu'));
				return;
			}

			character.atlas = FlxDestroyUtil.destroy(character.atlas);
			character.isAnimateAtlas = false;
			character.frames = newFrames;
		}

		character.color = FlxColor.WHITE;
		character.alpha = 1;

		for (anim in animsCopy)
		{
			var animAnim:String = '' + anim.anim;
			var animName:String = '' + anim.name;
			var animFps:Int = anim.fps;
			var animLoop:Bool = !!anim.loop;
			var animIndices:Array<Int> = anim.indices;
			addAnimation(animAnim, animName, animFps, animLoop, animIndices);
		}

		character.scale.set(character.jsonScale, character.jsonScale);
		character.updateHitbox();

		if (animsCopy.length > 0)
		{
			var canPlayLast:Bool = false;
			if (lastAnim != '')
			{
				if (!character.isAnimateAtlas)
					canPlayLast = character.animation.exists(lastAnim);
				else if (character.atlas != null && character.atlas.anim != null)
					canPlayLast = @:privateAccess character.atlas.anim.animsMap.exists(lastAnim);
			}

			if (canPlayLast)
				character.playAnim(lastAnim, true);
			else
				character.dance();
		}
		updatePointerPos(false);
		showStatus('Reloaded image: $imagePath');
	}

	function reloadCharacterOptions()
	{
		if(UI_characterbox == null) return;

		check_player.checked = character.isPlayer;
		imageInputText.text = character.imageFile;
		healthIconInputText.text = character.healthIcon;
		vocalsInputText.text = character.vocalsFile != null ? character.vocalsFile : '';
		singDurationStepper.value = character.singDuration;
		scaleStepper.value = character.jsonScale;
		flipXCheckBox.checked = character.originalFlipX;
		noAntialiasingCheckBox.checked = character.noAntialiasing;
		stableFlipCheckBox.checked = character.stableFlip;
		positionXStepper.value = character.positionArray[0];
		positionYStepper.value = character.positionArray[1];
		positionCameraXStepper.value = character.cameraPosition[0];
		positionCameraYStepper.value = character.cameraPosition[1];
		reloadAnimationDropDown();
		syncAnimFields();
		updateHealthBar();
	}

	function selectAnimation(idx:Int, replay:Bool = true):Void
	{
		if(anims == null || anims.length == 0) return;
		flushArrowUndo();
		curAnim = FlxMath.wrap(idx, 0, anims.length - 1);
		character.animPaused = false;
		if(replay)
			character.playAnim(anims[curAnim].anim, true);
		updateText();
		syncAnimFields();
	}

	function syncAnimFields():Void
	{
		if(anims == null || anims.length == 0 || curAnim < 0 || curAnim >= anims.length) return;
		var anim:AnimArray = anims[curAnim];
		if(anim == null) return;

		if(animationDropDown != null) animationDropDown.selectedLabel = anim.anim;
		if(animationInputText != null) animationInputText.text = anim.anim;
		if(animationNameInputText != null) animationNameInputText.text = anim.name;
		if(animationLoopCheckBox != null) animationLoopCheckBox.checked = anim.loop;
		if(animationFramerate != null) animationFramerate.value = anim.fps;
		if(animationIndicesInputText != null)
		{
			var indicesStr:String = anim.indices != null ? anim.indices.toString() : '[]';
			animationIndicesInputText.text = indicesStr.substr(1, indicesStr.length - 2);
		}
	}

	function pushUndo(animName:String, oldX:Float, oldY:Float, newX:Float, newY:Float, type:Int = 0):Void
	{
		if(type == UNDO_OFFSET && (animName == null || animName == '')) return;
		var ox:Float = (type == UNDO_OFFSET) ? Math.round(oldX) : oldX;
		var oy:Float = (type == UNDO_OFFSET) ? Math.round(oldY) : oldY;
		var nx:Float = (type == UNDO_OFFSET) ? Math.round(newX) : newX;
		var ny:Float = (type == UNDO_OFFSET) ? Math.round(newY) : newY;
		if(ox == nx && oy == ny) return;

		undoStack.push({type: type, anim: animName, oldX: ox, oldY: oy, newX: nx, newY: ny});
		if(undoStack.length > 50) undoStack.shift();
		redoStack = [];
	}

	function flushArrowUndo():Void
	{
		if(!_arrowDragging) return;
		_arrowDragging = false;
		var anim = (anims != null && curAnim < anims.length) ? anims[curAnim] : null;
		if(anim != null && anim.anim == _arrowAnimName)
			pushUndo(_arrowAnimName, _arrowStartOffX, _arrowStartOffY, character.offset.x, character.offset.y, UNDO_OFFSET);
	}

	function applyOffsetByName(animName:String, x:Float, y:Float):Void
	{
		if(anims == null) return;
		var targetIdx:Int = -1;
		for (i in 0...anims.length)
		{
			if(anims[i].anim == animName)
			{
				targetIdx = i;
				break;
			}
		}
		if(targetIdx < 0) return;

		var anim = anims[targetIdx];
		var ix:Int = Math.round(x);
		var iy:Int = Math.round(y);
		anim.offsets[0] = ix;
		anim.offsets[1] = iy;
		character.addOffset(animName, ix, iy);

		if(curAnim != targetIdx)
		{
			curAnim = targetIdx;
			character.animPaused = false;
			character.playAnim(anim.anim, true);
			syncAnimFields();
		}
		else
		{
			character.offset.set(ix, iy);
		}
		unsavedProgress = true;
		updateText();
	}

	function applyUndoEntry(entry:EditorUndo, useNew:Bool):String
	{
		var x:Float = useNew ? entry.newX : entry.oldX;
		var y:Float = useNew ? entry.newY : entry.oldY;
		switch(entry.type)
		{
			case UNDO_CHAR_POS:
				character.positionArray[0] = x;
				character.positionArray[1] = y;
				if(positionXStepper != null) positionXStepper.value = x;
				if(positionYStepper != null) positionYStepper.value = y;
				updateCharacterPositions();
				unsavedProgress = true;
				return 'Char pos [$x, $y]';

			case UNDO_CAM_POS:
				character.cameraPosition[0] = x;
				character.cameraPosition[1] = y;
				if(positionCameraXStepper != null) positionCameraXStepper.value = x;
				if(positionCameraYStepper != null) positionCameraYStepper.value = y;
				updatePointerPos(false);
				unsavedProgress = true;
				return 'Camera pos [$x, $y]';

			default:
				applyOffsetByName(entry.anim, x, y);
				return '${entry.anim} [$x, $y]';
		}
	}

	function undoOffset():Void
	{
		flushArrowUndo();
		if(undoStack.length == 0)
		{
			showStatus('Nothing to undo');
			return;
		}
		var entry = undoStack.pop();
		redoStack.push(entry);
		showStatus('Undo: ' + applyUndoEntry(entry, false));
	}

	function redoOffset():Void
	{
		flushArrowUndo();
		if(redoStack.length == 0)
		{
			showStatus('Nothing to redo');
			return;
		}
		var entry = redoStack.pop();
		undoStack.push(entry);
		showStatus('Redo: ' + applyUndoEntry(entry, true));
	}

	function isMouseOverBox(box:PsychUIBox):Bool
	{
		if(box == null || !box.visible) return false;
		var w:Float = box.bg != null ? box.bg.width : box.width;
		var h:Float = box.isMinimized ? 20 : (box.bg != null ? box.bg.height : box.height);
		return _uiMouse.x >= box.x && _uiMouse.x <= box.x + w && _uiMouse.y >= box.y && _uiMouse.y <= box.y + h;
	}

	inline function isMouseOverUI():Bool
	{
		return !uiHidden && (isMouseOverBox(UI_box) || isMouseOverBox(UI_characterbox));
	}

	function setUIVisible(vis:Bool):Void
	{
		uiHidden = !vis;
		UI_box.visible = UI_box.active = vis;
		UI_characterbox.visible = UI_characterbox.active = vis;
		healthBar.visible = vis;
		healthIcon.visible = vis;
		animsTxt.visible = vis;
		cameraZoomText.visible = vis;
		frameAdvanceText.visible = vis;
		showStatus(vis ? 'UI shown' : 'UI hidden (press H to restore)');
	}

	var holdingArrowsTime:Float = 0;
	var holdingArrowsElapsed:Float = 0;
	var holdingFrameTime:Float = 0;
	var holdingFrameElapsed:Float = 0;

	override function update(elapsed:Float)
	{
		super.update(elapsed);

		FlxG.mouse.getScreenPosition(camHUD, _uiMouse);
		FlxG.mouse.getWorldPosition(camEditor, _worldMouse);

		if(statusTimer > 0)
		{
			statusTimer -= elapsed;
			if(statusTimer <= 0) statusTxt.text = '';
			else if(statusTimer < 0.5) statusTxt.alpha = statusTimer / 0.5;
		}

		if(helpBg.visible)
		{
			if(FlxG.keys.justPressed.F1 || FlxG.keys.justPressed.ESCAPE)
				helpBg.visible = helpTexts.visible = false;
			_prevUiX = _uiMouse.x;
			_prevUiY = _uiMouse.y;
			_ignoreMouseThisFrame = false;
			return;
		}

		if(PsychUIInputText.focusOn != null)
		{
			ClientPrefs.toggleVolumeKeys(false);
			_prevUiX = _uiMouse.x;
			_prevUiY = _uiMouse.y;
			_ignoreMouseThisFrame = false;
			return;
		}
		ClientPrefs.toggleVolumeKeys(true);

		var shiftMult:Float = 1;
		var ctrlMult:Float = 1;
		var shiftMultBig:Float = 1;
		if(FlxG.keys.pressed.SHIFT)
		{
			shiftMult = 4;
			shiftMultBig = 10;
		}
		if(FlxG.keys.pressed.CONTROL) ctrlMult = 0.25;

		var overUI:Bool = isMouseOverUI();
		var dxUi:Float = _uiMouse.x - _prevUiX;
		var dyUi:Float = _uiMouse.y - _prevUiY;

		if(FlxG.keys.pressed.CONTROL && FlxG.keys.justPressed.S)
		{
			if(FlxG.keys.pressed.SHIFT) saveCharacter();
			else quickSaveCharacter();
			_prevUiX = _uiMouse.x;
			_prevUiY = _uiMouse.y;
			_ignoreMouseThisFrame = false;
			return;
		}

		if(FlxG.keys.pressed.J) FlxG.camera.scroll.x -= elapsed * 500 * shiftMult * ctrlMult;
		if(FlxG.keys.pressed.K) FlxG.camera.scroll.y += elapsed * 500 * shiftMult * ctrlMult;
		if(FlxG.keys.pressed.L) FlxG.camera.scroll.x += elapsed * 500 * shiftMult * ctrlMult;
		if(FlxG.keys.pressed.I) FlxG.camera.scroll.y -= elapsed * 500 * shiftMult * ctrlMult;

		if(!overUI && FlxG.mouse.justPressedMiddle) _isPanning = true;
		if(_isPanning)
		{
			if(FlxG.mouse.pressedMiddle)
			{
				camEditor.scroll.x -= dxUi / camEditor.zoom;
				camEditor.scroll.y -= dyUi / camEditor.zoom;
			}
			else _isPanning = false;
		}

		var lastZoom:Float = camEditor.zoom;
		if(FlxG.keys.justPressed.R && !FlxG.keys.pressed.CONTROL)
		{
			camEditor.zoom = 1;
			updatePointerPos(true);
			showStatus('Camera reset (1x)');
		}
		else if(FlxG.keys.justPressed.F)
		{
			updatePointerPos(true);
			showStatus('Focused on character');
		}
		else if(!overUI && FlxG.mouse.wheel != 0)
		{
			var oldZoom:Float = camEditor.zoom;
			var newZoom:Float = FlxMath.bound(oldZoom * Math.pow(1.15, FlxG.mouse.wheel), 0.1, 3.0);
			if(newZoom != oldZoom)
			{
				var relX:Float = _uiMouse.x - camEditor.width * 0.5;
				var relY:Float = _uiMouse.y - camEditor.height * 0.5;
				camEditor.zoom = newZoom;
				camEditor.scroll.x += relX * (1 / oldZoom - 1 / newZoom);
				camEditor.scroll.y += relY * (1 / oldZoom - 1 / newZoom);
			}
		}
		else if(FlxG.keys.pressed.E && camEditor.zoom < 3)
		{
			camEditor.zoom = Math.min(3, camEditor.zoom + elapsed * camEditor.zoom * shiftMult * ctrlMult);
		}
		else if(FlxG.keys.pressed.Q && camEditor.zoom > 0.1)
		{
			camEditor.zoom = Math.max(0.1, camEditor.zoom - elapsed * camEditor.zoom * shiftMult * ctrlMult);
		}

		if(lastZoom != camEditor.zoom)
			cameraZoomText.text = 'Zoom: ' + FlxMath.roundDecimal(camEditor.zoom, 2) + 'x';

		if(!overUI && !_ignoreMouseThisFrame && FlxG.mouse.justPressed)
		{
			var handledClick:Bool = false;

			if(!uiHidden && anims != null && anims.length > 0 && !FlxG.keys.pressed.ALT)
			{
				var txtW:Float = Math.max(180, animsTxt.textField.textWidth + 12);
				var txtH:Float = animsTxt.textField.textHeight;
				if(_uiMouse.x >= animsTxt.x && _uiMouse.x <= animsTxt.x + txtW && _uiMouse.y >= animsTxt.y && _uiMouse.y <= animsTxt.y + txtH)
				{
					var lineH:Float = txtH / anims.length;
					var clickedIdx:Int = Std.int(FlxMath.bound(Math.floor((_uiMouse.y - animsTxt.y) / lineH), 0, anims.length - 1));
					selectAnimation(clickedIdx);
					handledClick = true;
				}
			}

			if(!handledClick && FlxG.keys.pressed.ALT)
			{
				_isDraggingCharPos = true;
				_charDragMouseX = _worldMouse.x;
				_charDragMouseY = _worldMouse.y;
				_charDragStartX = character.positionArray[0];
				_charDragStartY = character.positionArray[1];
				handledClick = true;
			}

			if(!handledClick && cameraFollowPointer != null)
			{
				var pad:Float = 12 / camEditor.zoom;
				if(_worldMouse.x >= cameraFollowPointer.x - pad && _worldMouse.x <= cameraFollowPointer.x + cameraFollowPointer.width + pad
					&& _worldMouse.y >= cameraFollowPointer.y - pad && _worldMouse.y <= cameraFollowPointer.y + cameraFollowPointer.height + pad)
				{
					_isDraggingCamPointer = true;
					_camDragOffX = _worldMouse.x - cameraFollowPointer.x;
					_camDragOffY = _worldMouse.y - cameraFollowPointer.y;
					_camDragStartX = character.cameraPosition[0];
					_camDragStartY = character.cameraPosition[1];
				}
			}
		}

		if(_isDraggingCamPointer)
		{
			if(FlxG.mouse.pressed)
			{
				var mp = character.getMidpoint(_tmpPoint);
				var targetX:Float = _worldMouse.x - _camDragOffX;
				var targetY:Float = _worldMouse.y - _camDragOffY;
				var newCamX:Float = !character.isPlayer ? (targetX - mp.x - 150) : (mp.x - 100 - targetX);
				var newCamY:Float = targetY - mp.y + 100;
				character.cameraPosition[0] = Math.round(newCamX);
				character.cameraPosition[1] = Math.round(newCamY);
				if(positionCameraXStepper != null) positionCameraXStepper.value = character.cameraPosition[0];
				if(positionCameraYStepper != null) positionCameraYStepper.value = character.cameraPosition[1];
				updatePointerPos(false);
				unsavedProgress = true;
			}
			else
			{
				_isDraggingCamPointer = false;
				pushUndo('', _camDragStartX, _camDragStartY, character.cameraPosition[0], character.cameraPosition[1], UNDO_CAM_POS);
				showStatus('Camera pos: [${character.cameraPosition[0]}, ${character.cameraPosition[1]}]');
			}
		}

		if(_isDraggingCharPos)
		{
			if(FlxG.mouse.pressed)
			{
				character.positionArray[0] = Math.round(_charDragStartX + (_worldMouse.x - _charDragMouseX));
				character.positionArray[1] = Math.round(_charDragStartY + (_worldMouse.y - _charDragMouseY));
				if(positionXStepper != null) positionXStepper.value = character.positionArray[0];
				if(positionYStepper != null) positionYStepper.value = character.positionArray[1];
				updateCharacterPositions();
				unsavedProgress = true;
			}
			else
			{
				_isDraggingCharPos = false;
				pushUndo('', _charDragStartX, _charDragStartY, character.positionArray[0], character.positionArray[1], UNDO_CHAR_POS);
				showStatus('Char pos: [${character.positionArray[0]}, ${character.positionArray[1]}]');
			}
		}

		if(anims.length > 1)
		{
			if(FlxG.keys.justPressed.W) selectAnimation(curAnim - 1);
			else if(FlxG.keys.justPressed.S && !FlxG.keys.pressed.CONTROL) selectAnimation(curAnim + 1);
		}

		var anim = anims[curAnim];
		var changedOffset:Bool = false;
		var moveKeysP = [FlxG.keys.justPressed.LEFT, FlxG.keys.justPressed.RIGHT, FlxG.keys.justPressed.UP, FlxG.keys.justPressed.DOWN];
		var moveKeys = [FlxG.keys.pressed.LEFT, FlxG.keys.pressed.RIGHT, FlxG.keys.pressed.UP, FlxG.keys.pressed.DOWN];

		if(moveKeysP.contains(true))
		{
			if(!_arrowDragging && anim != null)
			{
				_arrowDragging = true;
				_arrowAnimName = anim.anim;
				_arrowStartOffX = character.offset.x;
				_arrowStartOffY = character.offset.y;
			}
			character.offset.x += ((moveKeysP[0] ? 1 : 0) - (moveKeysP[1] ? 1 : 0)) * shiftMultBig;
			character.offset.y += ((moveKeysP[2] ? 1 : 0) - (moveKeysP[3] ? 1 : 0)) * shiftMultBig;
			changedOffset = true;
		}

		if(moveKeys.contains(true))
		{
			holdingArrowsTime += elapsed;
			if(holdingArrowsTime > 0.45)
			{
				holdingArrowsElapsed += elapsed;
				while(holdingArrowsElapsed > (1 / 60))
				{
					character.offset.x += ((moveKeys[0] ? 1 : 0) - (moveKeys[1] ? 1 : 0)) * shiftMultBig;
					character.offset.y += ((moveKeys[2] ? 1 : 0) - (moveKeys[3] ? 1 : 0)) * shiftMultBig;
					holdingArrowsElapsed -= (1 / 60);
					changedOffset = true;
				}
			}
		}
		else
		{
			holdingArrowsTime = 0;
			holdingArrowsElapsed = 0;
			flushArrowUndo();
		}

		if(!overUI && FlxG.mouse.justPressedRight && anim != null)
		{
			_isDraggingOffset = true;
			_dragAccX = character.offset.x;
			_dragAccY = character.offset.y;
			_dragStartOffX = character.offset.x;
			_dragStartOffY = character.offset.y;
			_dragAnimName = anim.anim;
		}
		if(_isDraggingOffset)
		{
			if(FlxG.mouse.pressedRight)
			{
				if(dxUi != 0 || dyUi != 0)
				{
					var dragMult:Float = (1.0 / camEditor.zoom) * (FlxG.keys.pressed.SHIFT ? 2.0 : 1.0) * ctrlMult;
					_dragAccX -= dxUi * dragMult;
					_dragAccY -= dyUi * dragMult;
					var rx:Int = Math.round(_dragAccX);
					var ry:Int = Math.round(_dragAccY);
					if(rx != Std.int(character.offset.x) || ry != Std.int(character.offset.y))
					{
						character.offset.set(rx, ry);
						changedOffset = true;
					}
				}
			}
			else
			{
				_isDraggingOffset = false;
				pushUndo(_dragAnimName, _dragStartOffX, _dragStartOffY, character.offset.x, character.offset.y, UNDO_OFFSET);
			}
		}

		if(FlxG.keys.pressed.CONTROL)
		{
			if(FlxG.keys.justPressed.C)
			{
				copiedOffset[0] = Math.round(character.offset.x);
				copiedOffset[1] = Math.round(character.offset.y);
				showStatus('Copied offset: [${copiedOffset[0]}, ${copiedOffset[1]}]');
			}
			else if(FlxG.keys.justPressed.V && anim != null)
			{
				pushUndo(anim.anim, character.offset.x, character.offset.y, copiedOffset[0], copiedOffset[1], UNDO_OFFSET);
				character.offset.set(copiedOffset[0], copiedOffset[1]);
				changedOffset = true;
				showStatus('Pasted offset: [${copiedOffset[0]}, ${copiedOffset[1]}]');
			}
			else if(FlxG.keys.justPressed.R && anim != null)
			{
				pushUndo(anim.anim, character.offset.x, character.offset.y, 0, 0, UNDO_OFFSET);
				character.offset.set(0, 0);
				changedOffset = true;
				showStatus('Reset offset: ${anim.anim}');
			}
			else if(FlxG.keys.justPressed.Z)
			{
				if(FlxG.keys.pressed.SHIFT) redoOffset();
				else undoOffset();
			}
			else if(FlxG.keys.justPressed.Y)
			{
				redoOffset();
			}
		}

		if(changedOffset && anim != null && anim.offsets != null)
		{
			var rx:Int = Math.round(character.offset.x);
			var ry:Int = Math.round(character.offset.y);
			anim.offsets[0] = rx;
			anim.offsets[1] = ry;

			character.addOffset(anim.anim, rx, ry);
			character.offset.set(rx, ry);
			unsavedProgress = true;
			updateText();
		}

		var txt = 'ERROR: No Animation Found';
		var clr = FlxColor.RED;
		if(!character.isAnimationNull())
		{
			if(FlxG.keys.pressed.A || FlxG.keys.pressed.D)
			{
				holdingFrameTime += elapsed;
				if(holdingFrameTime > 0.5) holdingFrameElapsed += elapsed;
			}
			else
			{
				holdingFrameTime = 0;
				holdingFrameElapsed = 0;
			}

			if(FlxG.keys.justPressed.SPACE)
			{
				character.animPaused = false;
				character.playAnim(character.getAnimationName(), true);
			}
			else if(FlxG.keys.justPressed.P)
			{
				character.animPaused = !character.animPaused;
			}

			var frames:Int = -1;
			var length:Int = -1;
			if(!character.isAnimateAtlas && character.animation.curAnim != null)
			{
				frames = character.animation.curAnim.curFrame;
				length = character.animation.curAnim.numFrames;
			}
			else if(character.isAnimateAtlas && character.atlas.anim != null)
			{
				frames = character.atlas.anim.curFrame;
				length = character.atlas.anim.length;
			}

			if(length >= 0)
			{
				if(FlxG.keys.justPressed.A || FlxG.keys.justPressed.D || holdingFrameTime > 0.5)
				{
					var isLeft:Bool = (holdingFrameTime > 0.5 && FlxG.keys.pressed.A) || FlxG.keys.justPressed.A;
					character.animPaused = true;

					if(holdingFrameTime <= 0.5 || holdingFrameElapsed > 0.1)
					{
						frames = FlxMath.wrap(frames + Std.int(isLeft ? -shiftMult : shiftMult), 0, length - 1);
						if(!character.isAnimateAtlas) character.animation.curAnim.curFrame = frames;
						else character.atlas.anim.curFrame = frames;
						if(holdingFrameElapsed > 0.1) holdingFrameElapsed -= 0.1;
					}
				}

				txt = 'Frames: ( $frames / ${length - 1} )' + (character.animPaused ? ' [PAUSED]' : '');
				clr = FlxColor.WHITE;
			}
		}
		if(txt != frameAdvanceText.text) frameAdvanceText.text = txt;
		frameAdvanceText.color = clr;

		if(FlxG.keys.justPressed.G)
		{
			if(FlxG.keys.pressed.SHIFT) toggleGhost();
			else makeGhost();
		}
		if(FlxG.keys.justPressed.H)
			setUIVisible(uiHidden);

		if(FlxG.keys.justPressed.F12)
		{
			silhouettes.visible = !silhouettes.visible;
			showStatus('Silhouettes: ' + (silhouettes.visible ? 'ON' : 'OFF'));
		}

		if(FlxG.keys.justPressed.F1)
		{
			helpBg.visible = helpTexts.visible = true;
		}
		else if(FlxG.keys.justPressed.ESCAPE)
		{
			if(uiHidden)
			{
				setUIVisible(true);
			}
			else if(!_goToPlayState)
			{
				if(!unsavedProgress)
				{
					MusicBeatState.switchState(new states.editors.MasterEditorMenu());
					FlxG.sound.playMusic(Paths.music('freakyMenu'));
				}
				else openSubState(new ExitConfirmationPrompt());
			}
			else
			{
				FlxG.mouse.visible = false;
				MusicBeatState.switchState(new PlayState());
			}
			return;
		}

		_prevUiX = _uiMouse.x;
		_prevUiY = _uiMouse.y;
		_ignoreMouseThisFrame = false;
	}

	final assetFolder = 'week1';
	inline function loadBG()
	{
		var lastLoaded = Paths.currentLevel;
		Paths.currentLevel = assetFolder;

		#if !BASE_GAME_FILES
		camEditor.bgColor = 0xFF666666;
		#else
		var bg:BGSprite = new BGSprite('stageback', -600, -200, 0.9, 0.9);
		add(bg);

		var stageFront:BGSprite = new BGSprite('stagefront', -650, 600, 0.9, 0.9);
		stageFront.setGraphicSize(Std.int(stageFront.width * 1.1));
		stageFront.updateHitbox();
		add(stageFront);
		#end

		dadPosition.set(100, 100);
		bfPosition.set(770, 100);

		Paths.currentLevel = lastLoaded;
	}

	inline function updatePointerPos(?snap:Bool = true)
	{
		if(character == null || cameraFollowPointer == null) return;

		var mp = character.getMidpoint(_tmpPoint);
		var offX:Float = !character.isPlayer ? (mp.x + 150 + character.cameraPosition[0]) : (mp.x - 100 - character.cameraPosition[0]);
		var offY:Float = mp.y - 100 + character.cameraPosition[1];
		cameraFollowPointer.setPosition(offX, offY);

		if(snap)
		{
			var pMid = cameraFollowPointer.getMidpoint(_tmpPoint);
			FlxG.camera.scroll.x = pMid.x - FlxG.width / 2;
			FlxG.camera.scroll.y = pMid.y - FlxG.height / 2;
		}
	}

	inline function updateHealthBar()
	{
		healthColorStepperR.value = character.healthColorArray[0];
		healthColorStepperG.value = character.healthColorArray[1];
		healthColorStepperB.value = character.healthColorArray[2];
		healthBar.leftBar.color = healthBar.rightBar.color = FlxColor.fromRGB(character.healthColorArray[0], character.healthColorArray[1], character.healthColorArray[2]);
		healthIcon.changeIcon(character.healthIcon, false);
		updatePresence();
	}

	inline function updatePresence()
	{
		#if DISCORD_ALLOWED
		DiscordClient.changePresence("Character Editor", "Character: " + _char, healthIcon.getCharacter());
		#end
	}

	inline function reloadAnimList(targetIdx:Int = 0)
	{
		anims = character.animationsArray;
		curAnim = (anims.length > 0) ? Std.int(FlxMath.bound(targetIdx, 0, anims.length - 1)) : 0;
		if(anims.length > 0)
		{
			character.animPaused = false;
			character.playAnim(anims[curAnim].anim, true);
		}

		updateText();
		if(animationDropDown != null) reloadAnimationDropDown();
		syncAnimFields();
	}

	inline function updateText()
	{
		animsTxt.removeFormat(selectedFormat);

		var intendText:String = '';
		for (num => anim in anims)
		{
			if(num > 0) intendText += '\n';

			if(num == curAnim)
			{
				var n:Int = intendText.length;
				intendText += '> ' + anim.anim + ': ' + anim.offsets;
				animsTxt.addFormat(selectedFormat, n, intendText.length);
			}
			else intendText += anim.anim + ': ' + anim.offsets;
		}
		animsTxt.text = intendText;
	}

	inline function updateCharacterPositions()
	{
		if((character != null && !character.isPlayer) || (character == null && predictCharacterIsNotPlayer(_char))) character.setPosition(dadPosition.x, dadPosition.y);
		else character.setPosition(bfPosition.x, bfPosition.y);

		character.x += character.positionArray[0];
		character.y += character.positionArray[1];
		updatePointerPos(false);
	}

	inline function predictCharacterIsNotPlayer(name:String)
	{
		return (name != 'bf' && !name.startsWith('bf-') && !name.endsWith('-player') && !name.endsWith('-playable') && !name.endsWith('-dead')) ||
				name.endsWith('-opponent') || name.startsWith('gf-') || name.endsWith('-gf') || name == 'gf';
	}

	function addAnimation(anim:String, name:String, fps:Float, loop:Bool, indices:Array<Int>)
	{
		if (!character.isAnimateAtlas)
		{
			if (character.frames == null) return;
			if (indices != null && indices.length > 0)
				character.animation.addByIndices(anim, name, indices, "", fps, loop);
			else
				character.animation.addByPrefix(anim, name, fps, loop);
		}
		else
		{
			if (character.atlas == null || character.atlas.anim == null) return;
			if (indices != null && indices.length > 0)
				character.atlas.anim.addBySymbolIndices(anim, name, indices, fps, loop);
			else
				character.atlas.anim.addBySymbol(anim, name, fps, loop);
		}

		if (!character.hasAnimation(anim))
			character.addOffset(anim, 0, 0);
	}

	inline function newAnim(anim:String, name:String):AnimArray
	{
		return {
			offsets: [0, 0],
			loop: false,
			fps: 24,
			anim: anim,
			indices: [],
			name: name
		};
	}

	var characterList:Array<String> = [];
	function reloadCharacterDropDown()
	{
		characterList = Mods.mergeAllTextsNamed('data/characterList.txt');
		var foldersToCheck:Array<String> = Mods.directoriesWithFile(Paths.getSharedPath(), 'characters/');
		for (folder in foldersToCheck)
			for (file in FileSystem.readDirectory(folder))
				if(file.toLowerCase().endsWith('.json'))
				{
					var charToCheck:String = file.substr(0, file.length - 5);
					if(!characterList.contains(charToCheck))
						characterList.push(charToCheck);
				}

		if(characterList.length < 1) characterList.push('');
		charDropDown.list = characterList;
		charDropDown.selectedLabel = _char;
	}

	function reloadAnimationDropDown()
	{
		var animList:Array<String> = [];
		for (anim in anims) animList.push(anim.anim);
		if(animList.length < 1) animList.push('NO ANIMATIONS');

		animationDropDown.list = animList;
		if(anims.length > 0 && curAnim < anims.length)
			animationDropDown.selectedLabel = anims[curAnim].anim;
	}

	var _file:FileReference;
	function cleanupFileRef():Void
	{
		if(_file == null) return;
		_file.removeEventListener(#if desktop Event.SELECT #else Event.COMPLETE #end, onSaveComplete);
		_file.removeEventListener(Event.CANCEL, onSaveCancel);
		_file.removeEventListener(IOErrorEvent.IO_ERROR, onSaveError);
		_file = null;
	}

	function onSaveComplete(_):Void
	{
		cleanupFileRef();
		unsavedProgress = false;
		showStatus('Saved: $_char.json', FlxColor.LIME);
		FlxG.log.notice("Successfully saved file.");
	}

	function onSaveCancel(_):Void
	{
		cleanupFileRef();
	}

	function onSaveError(_):Void
	{
		cleanupFileRef();
		showStatus('Error saving file!', FlxColor.RED);
		FlxG.log.error("Problem saving file");
	}

	function getCharacterJsonData():String
	{
		var json:Dynamic = {
			"animations": character.animationsArray,
			"image": character.imageFile,
			"scale": character.jsonScale,
			"sing_duration": character.singDuration,
			"healthicon": character.healthIcon,

			"position": character.positionArray,
			"camera_position": character.cameraPosition,

			"flip_x": character.originalFlipX,
			"no_antialiasing": character.noAntialiasing,
			"healthbar_colors": character.healthColorArray,
			"vocals_file": character.vocalsFile,
			"_editor_isPlayer": character.isPlayer
		};

		if (character.stableFlip)
			json.stable_flip = true;
		return PsychJsonPrinter.print(json, ['offsets', 'position', 'healthbar_colors', 'camera_position', 'indices']);
	}

	function quickSaveCharacter():Void
	{
		#if sys
		var data:String = getCharacterJsonData();
		if (data.length == 0) return;

		var savePath:String = null;
		var relPath:String = 'characters/$_char.json';
		#if MODS_ALLOWED
		var modPath:String = Paths.modFolders(relPath);
		if (FileSystem.exists(modPath))
			savePath = modPath;
		#end
		if (savePath == null)
		{
			var found:String = Paths.getPath(relPath, TEXT, null, true);
			if (found != null && FileSystem.exists(found))
				savePath = found;
		}

		if (savePath != null)
		{
			try
			{
				File.saveContent(savePath, data);
				unsavedProgress = false;
				showStatus('Quick Saved: $savePath', FlxColor.LIME);
				FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
				return;
			}
			catch (e:Dynamic)
			{
				showStatus('Quick save failed: $e', FlxColor.RED);
			}
		}
		#end
		saveCharacter();
	}

	function saveCharacter()
	{
		if(_file != null) return;

		var data:String = getCharacterJsonData();
		if (data.length > 0)
		{
			_file = new FileReference();
			_file.addEventListener(#if desktop Event.SELECT #else Event.COMPLETE #end, onSaveComplete);
			_file.addEventListener(Event.CANCEL, onSaveCancel);
			_file.addEventListener(IOErrorEvent.IO_ERROR, onSaveError);
			_file.save(data, '$_char.json');
		}
	}
}