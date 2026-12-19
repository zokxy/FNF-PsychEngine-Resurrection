package states.editors;

import backend.StageData;
import backend.PsychCamera;
import objects.Character;
import psychlua.LuaUtils;

import flixel.FlxObject;
import flixel.addons.display.FlxBackdrop;
import flixel.addons.display.FlxGridOverlay;
import flixel.math.FlxRect;
import flixel.util.FlxDestroyUtil;

import openfl.utils.Assets;
import openfl.net.FileReference;
import openfl.events.Event;
import openfl.events.IOErrorEvent;

import psychlua.ModchartSprite;
import flash.net.FileFilter;

import states.editors.content.Prompt;
import states.editors.content.PreloadListSubState;

typedef StageUndo = {
	var type:Int;
	var spr:StageEditorMetaSprite;
	var oldX:Float;
	var oldY:Float;
	var newX:Float;
	var newY:Float;
	var oldIdx:Int;
	var newIdx:Int;
}

typedef StageAnimUndo = {
	var anim:String;
	var oldOff:Array<Int>;
	var newOff:Array<Int>;
}

class StageEditorState extends MusicBeatState implements PsychUIEventHandler.PsychUIEvent
{
	static inline var UNDO_MOVE:Int = 0;
	static inline var UNDO_ORDER:Int = 1;
	static inline var UNDO_CREATE:Int = 2;
	static inline var UNDO_DELETE:Int = 3;

	final minZoom:Float = 0.1;
	final maxZoom:Float = 2.0;

	var gf:Character;
	var dad:Character;
	var boyfriend:Character;
	var stageJson:StageFile;

	var camGame:FlxCamera;
	public var camHUD:FlxCamera;

	var UI_stagebox:PsychUIBox;
	var UI_box:PsychUIBox;
	var spriteList_box:PsychUIBox;
	var stageSprites:Array<StageEditorMetaSprite> = [];

	var lastLoadedStage:String;
	var camFollow:FlxObject = new FlxObject(0, 0, 1, 1);

	var helpBg:FlxSprite;
	var helpTexts:FlxSpriteGroup;
	var posTxt:FlxText;
	var zoomTxt:FlxText;
	var outputTxt:FlxText;
	var hudHidden:Bool = false;

	var animationEditor:StageEditorAnimationSubstate;
	var unsavedProgress:Bool = false;

	var selectionSprites:FlxSpriteGroup = new FlxSpriteGroup();

	var _uiMouse:FlxPoint = FlxPoint.get();
	var _prevUiX:Float = 0;
	var _prevUiY:Float = 0;
	var _ignoreMouseThisFrame:Bool = false;

	var _isPanning:Bool = false;
	var _isDraggingSprite:Bool = false;
	var _dragSpr:StageEditorMetaSprite = null;
	var _dragAccX:Float = 0;
	var _dragAccY:Float = 0;
	var _dragStartX:Float = 0;
	var _dragStartY:Float = 0;

	var _arrowDragging:Bool = false;
	var _arrowSpr:StageEditorMetaSprite = null;
	var _arrowStartX:Float = 0;
	var _arrowStartY:Float = 0;
	var _holdingArrowsTime:Float = 0;
	var _holdingArrowsElapsed:Float = 0;

	var undoStack:Array<StageUndo> = [];
	var redoStack:Array<StageUndo> = [];

	public function new(stageToLoad:String = 'stage', cachedJson:StageFile = null)
	{
		lastLoadedStage = stageToLoad;
		stageJson = cachedJson;
		super();
	}

	override function create()
	{
		Paths.clearStoredMemory();
		Paths.clearUnusedMemory();

		camGame = initPsychCamera();
		camHUD = new FlxCamera();
		camHUD.bgColor.alpha = 0;
		FlxG.cameras.add(camHUD, false);

		#if DISCORD_ALLOWED
		DiscordClient.changePresence('Stage Editor', 'Stage: ' + lastLoadedStage);
		#end

		if (stageJson == null) stageJson = StageData.getStageFile(lastLoadedStage);
		FlxG.camera.follow(null, LOCKON, 0);

		loadJsonAssetDirectory();
		gf = new Character(0, 0, stageJson._editorMeta != null ? stageJson._editorMeta.gf : 'gf');
		gf.visible = !(stageJson.hide_girlfriend);
		gf.scrollFactor.set(0.95, 0.95);
		dad = new Character(0, 0, stageJson._editorMeta != null ? stageJson._editorMeta.dad : 'dad');
		boyfriend = new Character(0, 0, stageJson._editorMeta != null ? stageJson._editorMeta.boyfriend : 'bf', true);

		for (i in 0...4)
		{
			var spr:FlxSprite = new FlxSprite().makeGraphic(1, 1, FlxColor.LIME);
			spr.alpha = 0.8;
			selectionSprites.add(spr);
		}

		FlxG.camera.zoom = stageJson.defaultZoom;
		repositionGirlfriend();
		repositionDad();
		repositionBoyfriend();
		var point = focusOnTarget('boyfriend');
		FlxG.camera.scroll.set(point.x - FlxG.width / 2, point.y - FlxG.height / 2);

		screenUI();
		spriteCreatePopup();
		editorUI();

		add(camFollow);
		updateSpriteList();

		addHelpScreen();
		FlxG.mouse.visible = true;
		animationEditor = new StageEditorAnimationSubstate(camHUD);
		updateZoomText();

		super.create();
	}

	function loadJsonAssetDirectory()
	{
		var directory:String = 'shared';
		var weekDir:String = stageJson.directory;
		if (weekDir != null && weekDir.length > 0) directory = weekDir;

		Paths.setCurrentLevel(directory);
	}

	var showSelectionQuad:Bool = true;
	function addHelpScreen()
	{
		#if FLX_DEBUG
		var btn = 'F3';
		#else
		var btn = 'F2';
		#end

		var str:Array<String> = [
			"CAMERA",
			"Mouse Wheel / E, Q - Zoom In/Out",
			"Middle Drag / I, J, K, L - Pan Camera",
			"1 / 2 / 3 - Focus Opponent / Boyfriend / Girlfriend",
			"R - Reset Zoom | Shift + R - Reset Zoom & Center",
			"",
			"OBJECTS",
			"Left Click on Stage / W, S - Select Object",
			"Right Click Drag / Arrow Keys - Move Object",
			"[ / ] - Move Layer Down / Up | Ctrl + D - Duplicate",
			"Delete / Backspace - Delete Selected Sprite",
			"Ctrl + Z / Ctrl + Y - Undo / Redo",
			"",
			"OTHER",
			"Ctrl + S - Quick Save | Ctrl + Shift + S - Save As",
			'H / $btn - Toggle HUD | F12 - Toggle Selection Box',
			"Hold Shift (Faster) / Ctrl (Pixel-by-Pixel)"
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
			if (txt.length < 1) continue;

			var isHeader:Bool = (txt == "CAMERA" || txt == "OBJECTS" || txt == "OTHER");
			var helpText:FlxText = new FlxText(0, 0, 720, txt, isHeader ? 18 : 15);
			helpText.setFormat(null, isHeader ? 18 : 15, isHeader ? FlxColor.YELLOW : FlxColor.WHITE, CENTER, OUTLINE_FAST, FlxColor.BLACK);
			helpText.borderColor = FlxColor.BLACK;
			helpText.scrollFactor.set();
			helpText.borderSize = 1;
			helpText.screenCenter();
			helpText.y += ((i - str.length / 2) * 29) + 14;
			helpText.active = false;
			helpTexts.add(helpText);
		}
		helpTexts.active = helpTexts.visible = false;
		add(helpTexts);
	}

	function clearUndoStacks():Void
	{
		for (entry in undoStack)
		{
			if (entry.type == UNDO_DELETE && entry.spr != null && !stageSprites.contains(entry.spr) && !StageData.reservedNames.contains(entry.spr.type))
				entry.spr.sprite = FlxDestroyUtil.destroy(entry.spr.sprite);
		}
		for (entry in redoStack)
		{
			if (entry.type == UNDO_CREATE && entry.spr != null && !stageSprites.contains(entry.spr) && !StageData.reservedNames.contains(entry.spr.type))
				entry.spr.sprite = FlxDestroyUtil.destroy(entry.spr.sprite);
		}
		undoStack = [];
		redoStack = [];
	}

	function clearRedoStack():Void
	{
		for (entry in redoStack)
		{
			if (entry.type == UNDO_CREATE && entry.spr != null && !stageSprites.contains(entry.spr) && !StageData.reservedNames.contains(entry.spr.type))
				entry.spr.sprite = FlxDestroyUtil.destroy(entry.spr.sprite);
		}
		redoStack = [];
	}

	function pushUndo(entry:StageUndo):Void
	{
		clearRedoStack();
		undoStack.push(entry);
		while (undoStack.length > 50)
		{
			var dropped:StageUndo = undoStack.shift();
			if (dropped != null && dropped.type == UNDO_DELETE && dropped.spr != null && !stageSprites.contains(dropped.spr) && !StageData.reservedNames.contains(dropped.spr.type))
				dropped.spr.sprite = FlxDestroyUtil.destroy(dropped.spr.sprite);
		}
	}

	function selectMetaSprite(spr:StageEditorMetaSprite):Void
	{
		if (spr == null) return;
		var idx:Int = stageSprites.indexOf(spr);
		if (idx < 0) return;
		spriteListRadioGroup.checked = spriteListRadioGroup.labels.length - idx - 1;
		checkUIOnObject();
		updateSelectedUI();
	}

	function applySpritePos(spr:StageEditorMetaSprite, x:Float, y:Float):Void
	{
		if (spr == null) return;
		spr.x = x;
		spr.y = y;
		var displayX:Float = Math.round(x);
		var displayY:Float = Math.round(y);
		if (Std.isOfType(spr.sprite, Character))
		{
			var char:Character = cast spr.sprite;
			switch (spr.type)
			{
				case 'boyfriend':
					stageJson.boyfriend[0] = displayX = Math.round(spr.x - char.positionArray[0]);
					stageJson.boyfriend[1] = displayY = Math.round(spr.y - char.positionArray[1]);
				case 'gf':
					stageJson.girlfriend[0] = displayX = Math.round(spr.x - char.positionArray[0]);
					stageJson.girlfriend[1] = displayY = Math.round(spr.y - char.positionArray[1]);
				case 'dad':
					stageJson.opponent[0] = displayX = Math.round(spr.x - char.positionArray[0]);
					stageJson.opponent[1] = displayY = Math.round(spr.y - char.positionArray[1]);
			}
			_updateCamera();
		}
		if (getSelected(false) == spr)
		{
			posTxt.text = 'X: $displayX\nY: $displayY';
			posTxt.visible = true;
		}
		unsavedProgress = true;
	}

	function flushArrowUndo():Void
	{
		if (!_arrowDragging) return;
		_arrowDragging = false;
		if (_arrowSpr != null && (_arrowSpr.x != _arrowStartX || _arrowSpr.y != _arrowStartY))
		{
			pushUndo({
				type: UNDO_MOVE,
				spr: _arrowSpr,
				oldX: _arrowStartX,
				oldY: _arrowStartY,
				newX: _arrowSpr.x,
				newY: _arrowSpr.y,
				oldIdx: -1,
				newIdx: -1
			});
		}
		_arrowSpr = null;
	}

	function performUndo():Void
	{
		flushArrowUndo();
		if (undoStack.length == 0)
		{
			showOutput('Nothing to undo', true);
			return;
		}
		var entry:StageUndo = undoStack.pop();
		redoStack.push(entry);

		switch (entry.type)
		{
			case UNDO_MOVE:
				applySpritePos(entry.spr, entry.oldX, entry.oldY);
				selectMetaSprite(entry.spr);
				showOutput('Undo Move: ${getMetaLabel(entry.spr)}');

			case UNDO_ORDER:
				stageSprites.remove(entry.spr);
				var targetIdx:Int = Std.int(FlxMath.bound(entry.oldIdx, 0, stageSprites.length));
				stageSprites.insert(targetIdx, entry.spr);
				updateSpriteListRadio();
				selectMetaSprite(entry.spr);
				unsavedProgress = true;
				showOutput('Undo Order: ${getMetaLabel(entry.spr)}');

			case UNDO_CREATE:
				stageSprites.remove(entry.spr);
				updateSpriteListRadio();
				checkUIOnObject();
				updateSelectedUI();
				unsavedProgress = true;
				showOutput('Undo Create: ${getMetaLabel(entry.spr)}');

			case UNDO_DELETE:
				var targetIdx:Int = Std.int(FlxMath.bound(entry.oldIdx, 0, stageSprites.length));
				stageSprites.insert(targetIdx, entry.spr);
				updateSpriteListRadio();
				selectMetaSprite(entry.spr);
				unsavedProgress = true;
				showOutput('Undo Delete: ${getMetaLabel(entry.spr)}');
		}
	}

	function performRedo():Void
	{
		flushArrowUndo();
		if (redoStack.length == 0)
		{
			showOutput('Nothing to redo', true);
			return;
		}
		var entry:StageUndo = redoStack.pop();
		undoStack.push(entry);

		switch (entry.type)
		{
			case UNDO_MOVE:
				applySpritePos(entry.spr, entry.newX, entry.newY);
				selectMetaSprite(entry.spr);
				showOutput('Redo Move: ${getMetaLabel(entry.spr)}');

			case UNDO_ORDER:
				stageSprites.remove(entry.spr);
				var targetIdx:Int = Std.int(FlxMath.bound(entry.newIdx, 0, stageSprites.length));
				stageSprites.insert(targetIdx, entry.spr);
				updateSpriteListRadio();
				selectMetaSprite(entry.spr);
				unsavedProgress = true;
				showOutput('Redo Order: ${getMetaLabel(entry.spr)}');

			case UNDO_CREATE:
				var targetIdx:Int = Std.int(FlxMath.bound(entry.newIdx, 0, stageSprites.length));
				stageSprites.insert(targetIdx, entry.spr);
				updateSpriteListRadio();
				selectMetaSprite(entry.spr);
				unsavedProgress = true;
				showOutput('Redo Create: ${getMetaLabel(entry.spr)}');

			case UNDO_DELETE:
				stageSprites.remove(entry.spr);
				updateSpriteListRadio();
				checkUIOnObject();
				updateSelectedUI();
				unsavedProgress = true;
				showOutput('Redo Delete: ${getMetaLabel(entry.spr)}');
		}
	}

	inline function getMetaLabel(spr:StageEditorMetaSprite):String
	{
		if (spr == null) return '';
		return switch (spr.type)
		{
			case 'gf': 'Girlfriend';
			case 'boyfriend': 'Boyfriend';
			case 'dad': 'Opponent';
			default: spr.name;
		}
	}

	function updateSpriteList()
	{
		clearUndoStacks();
		for (spr in stageSprites)
			if (spr != null && !StageData.reservedNames.contains(spr.type))
				spr.sprite = FlxDestroyUtil.destroy(spr.sprite);

		stageSprites = [];
		var list:Map<String, FlxSprite> = [];
		if (stageJson.objects != null && stageJson.objects.length > 0)
		{
			list = StageData.addObjectsToState(stageJson.objects, gf, dad, boyfriend, null, true);
			for (key => spr in list)
				stageSprites[spr.ID] = new StageEditorMetaSprite(stageJson.objects[spr.ID], spr);
		}

		for (character in ['gf', 'dad', 'boyfriend'])
			if (!list.exists(character))
				stageSprites.push(new StageEditorMetaSprite({type: character}, Reflect.field(this, character)));

		updateSpriteListRadio();
		checkUIOnObject();
		updateSelectedUI();
	}

	var spriteListRadioGroup:PsychUIRadioGroup;
	var focusRadioGroup:PsychUIRadioGroup;

	function screenUI()
	{
		var lowQualityCheckbox:PsychUICheckBox = null;
		var highQualityCheckbox:PsychUICheckBox = null;
		function visibilityFilterUpdate()
		{
			curFilters = 0;
			if (lowQualityCheckbox.checked) curFilters |= LOW_QUALITY;
			if (highQualityCheckbox.checked) curFilters |= HIGH_QUALITY;
		}

		spriteList_box = new PsychUIBox(25, 40, 250, 200, ['Sprite List']);
		spriteList_box.scrollFactor.set();
		spriteList_box.cameras = [camHUD];
		add(spriteList_box);
		addSpriteListBox();

		var bg:FlxSprite = new FlxSprite(0, FlxG.height - 60).makeGraphic(1, 1, FlxColor.BLACK);
		bg.cameras = [camHUD];
		bg.alpha = 0.4;
		bg.scale.set(FlxG.width, FlxG.height - bg.y);
		bg.updateHitbox();
		add(bg);

		var tipText:FlxText = new FlxText(0, FlxG.height - 44, 460, 'F1: Help | Ctrl+S: Save | Click: Pick', 18);
		tipText.alignment = CENTER;
		tipText.cameras = [camHUD];
		tipText.scrollFactor.set();
		tipText.screenCenter(X);
		tipText.active = false;
		add(tipText);

		var targetTxt:FlxText = new FlxText(30, FlxG.height - 52, 300, 'Camera Target (1/2/3)', 16);
		targetTxt.alignment = CENTER;
		targetTxt.cameras = [camHUD];
		targetTxt.scrollFactor.set();
		targetTxt.active = false;
		add(targetTxt);

		focusRadioGroup = new PsychUIRadioGroup(targetTxt.x, FlxG.height - 24, ['dad', 'boyfriend', 'gf'], 10, 0, true);
		focusRadioGroup.onClick = function()
		{
			focusCameraTarget(focusRadioGroup.checked);
		}
		focusRadioGroup.radios[0].label = 'Opponent';
		focusRadioGroup.radios[1].label = 'Boyfriend';
		focusRadioGroup.radios[2].label = 'Girlfriend';

		for (radio in focusRadioGroup.radios)
			radio.text.size = 11;

		focusRadioGroup.cameras = [camHUD];
		add(focusRadioGroup);

		lowQualityCheckbox = new PsychUICheckBox(FlxG.width - 240, FlxG.height - 36, 'Can see Low Quality Sprites?', 90);
		lowQualityCheckbox.cameras = [camHUD];
		lowQualityCheckbox.onClick = visibilityFilterUpdate;
		lowQualityCheckbox.checked = false;
		add(lowQualityCheckbox);

		highQualityCheckbox = new PsychUICheckBox(FlxG.width - 120, FlxG.height - 36, 'Can see High Quality Sprites?', 90);
		highQualityCheckbox.cameras = [camHUD];
		highQualityCheckbox.onClick = visibilityFilterUpdate;
		highQualityCheckbox.checked = true;
		add(highQualityCheckbox);
		visibilityFilterUpdate();

		posTxt = new FlxText(0, 42, 500, 'X: 0\nY: 0', 22);
		posTxt.setFormat(Paths.font('vcr.ttf'), 22, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		posTxt.borderSize = 2;
		posTxt.cameras = [camHUD];
		posTxt.screenCenter(X);
		posTxt.visible = false;
		add(posTxt);

		zoomTxt = new FlxText(0, 14, 240, 'Zoom: 1x', 16);
		zoomTxt.setFormat(Paths.font('vcr.ttf'), 16, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		zoomTxt.borderSize = 1;
		zoomTxt.cameras = [camHUD];
		zoomTxt.screenCenter(X);
		add(zoomTxt);

		outputTxt = new FlxText(0, FlxG.height - 96, 800, '', 20);
		outputTxt.alignment = CENTER;
		outputTxt.borderStyle = OUTLINE_FAST;
		outputTxt.borderSize = 1;
		outputTxt.cameras = [camHUD];
		outputTxt.screenCenter(X);
		outputTxt.alpha = 0;
		add(outputTxt);
	}

	function focusCameraTarget(idx:Int):Void
	{
		if (idx < 0 || idx >= focusRadioGroup.labels.length) return;
		focusRadioGroup.checked = idx;
		var point = focusOnTarget(focusRadioGroup.labels[idx]);
		camFollow.setPosition(point.x, point.y);
		FlxG.camera.target = camFollow;
	}

	function moveSelectedLayer(dir:Int):Void
	{
		var selected:Int = spriteListRadioGroup.checked;
		if (selected < 0) return;

		var oldIdx:Int = spriteListRadioGroup.labels.length - selected - 1;
		var spr = stageSprites[oldIdx];
		if (spr == null) return;

		var newIdx:Int = Std.int(FlxMath.bound(oldIdx + dir, 0, stageSprites.length - 1));
		if (newIdx == oldIdx) return;

		stageSprites.remove(spr);
		stageSprites.insert(newIdx, spr);
		pushUndo({type: UNDO_ORDER, spr: spr, oldX: 0, oldY: 0, newX: 0, newY: 0, oldIdx: oldIdx, newIdx: newIdx});
		updateSpriteListRadio();
		selectMetaSprite(spr);
		unsavedProgress = true;
	}

	function duplicateSelectedSprite():Void
	{
		var selected:Int = spriteListRadioGroup.checked;
		if (selected < 0) return;

		var idx:Int = spriteListRadioGroup.labels.length - selected - 1;
		var spr = stageSprites[idx];
		if (spr == null || StageData.reservedNames.contains(spr.type)) return;

		var copiedSpr = new ModchartSprite();
		var copiedMeta:StageEditorMetaSprite = new StageEditorMetaSprite(null, copiedSpr);
		copiedMeta.type = spr.type;
		copiedMeta.name = findUnoccupiedName('${spr.name}_copy');
		copiedMeta.filters = spr.filters;

		if (spr.type == 'square')
		{
			copiedSpr.makeGraphic(1, 1, FlxColor.WHITE);
		}
		else
		{
			copiedMeta.image = spr.image;
			copiedMeta.antialiasing = spr.antialiasing;
			copiedMeta.flipX = spr.flipX;
			copiedMeta.flipY = spr.flipY;
		}

		copiedMeta.color = spr.color;
		copiedMeta.alpha = spr.alpha;
		copiedMeta.angle = spr.angle;
		copiedMeta.setScale(spr.scale[0], spr.scale[1]);
		copiedMeta.setScrollFactor(spr.scroll[0], spr.scroll[1]);
		copiedMeta.x = spr.x + 20;
		copiedMeta.y = spr.y + 20;
		copiedMeta.firstAnimation = spr.firstAnimation;

		if (spr.animations != null)
		{
			copiedMeta.animations = [];
			for (anim in spr.animations)
			{
				if (anim == null || anim.anim == null) continue;
				var animCopy:AnimArray = {
					anim: anim.anim,
					name: anim.name,
					fps: anim.fps,
					loop: anim.loop,
					indices: anim.indices != null ? anim.indices.copy() : [],
					offsets: anim.offsets != null ? anim.offsets.copy() : null
				};
				copiedMeta.animations.push(animCopy);
				if (animCopy.indices != null && animCopy.indices.length > 0)
					copiedSpr.animation.addByIndices(animCopy.anim, animCopy.name, animCopy.indices, '', animCopy.fps, animCopy.loop);
				else
					copiedSpr.animation.addByPrefix(animCopy.anim, animCopy.name, animCopy.fps, animCopy.loop);

				if (animCopy.offsets != null && animCopy.offsets.length > 1)
					copiedSpr.addOffset(animCopy.anim, animCopy.offsets[0], animCopy.offsets[1]);

				if (copiedSpr.animation.curAnim == null || copiedMeta.firstAnimation == animCopy.anim)
					copiedSpr.playAnim(animCopy.anim, true);
			}
		}

		insertMeta(copiedMeta, 1);
		showOutput('Duplicated: ${copiedMeta.name}');
	}

	function deleteSelectedSprite():Void
	{
		var selected:Int = spriteListRadioGroup.checked;
		if (selected < 0) return;

		var idx:Int = spriteListRadioGroup.labels.length - selected - 1;
		var spr = stageSprites[idx];
		if (spr == null || StageData.reservedNames.contains(spr.type)) return;

		stageSprites.remove(spr);
		pushUndo({type: UNDO_DELETE, spr: spr, oldX: 0, oldY: 0, newX: 0, newY: 0, oldIdx: idx, newIdx: -1});
		updateSpriteListRadio();
		checkUIOnObject();
		updateSelectedUI();
		unsavedProgress = true;
		showOutput('Deleted: ${spr.name}');
	}

	function addSpriteListBox()
	{
		var tab_group = spriteList_box.getTab('Sprite List').menu;
		spriteListRadioGroup = new PsychUIRadioGroup(10, 10, [], 25, 18, false, 200);
		spriteListRadioGroup.cameras = [camHUD];
		spriteListRadioGroup.onClick = function()
		{
			updateSelectedUI();
		}
		tab_group.add(spriteListRadioGroup);

		var buttonX = spriteList_box.x + spriteList_box.width - 10;
		var buttonY = spriteListRadioGroup.y - 30;
		var buttonMoveUp:PsychUIButton = new PsychUIButton(buttonX, buttonY, 'Move Up', function() moveSelectedLayer(1));
		buttonMoveUp.cameras = [camHUD];
		tab_group.add(buttonMoveUp);

		var buttonMoveDown:PsychUIButton = new PsychUIButton(buttonX, buttonY + 30, 'Move Down', function() moveSelectedLayer(-1));
		buttonMoveDown.cameras = [camHUD];
		tab_group.add(buttonMoveDown);

		var buttonCreate:PsychUIButton = new PsychUIButton(buttonX, buttonY + 60, 'New', function() createPopup.visible = createPopup.active = true);
		buttonCreate.cameras = [camHUD];
		buttonCreate.normalStyle.bgColor = FlxColor.GREEN;
		buttonCreate.normalStyle.textColor = FlxColor.WHITE;
		tab_group.add(buttonCreate);

		var buttonDuplicate:PsychUIButton = new PsychUIButton(buttonX, buttonY + 90, 'Duplicate', duplicateSelectedSprite);
		buttonDuplicate.cameras = [camHUD];
		buttonDuplicate.normalStyle.bgColor = FlxColor.BLUE;
		buttonDuplicate.normalStyle.textColor = FlxColor.WHITE;
		tab_group.add(buttonDuplicate);

		var buttonDelete:PsychUIButton = new PsychUIButton(buttonX, buttonY + 120, 'Delete', deleteSelectedSprite);
		buttonDelete.cameras = [camHUD];
		buttonDelete.normalStyle.bgColor = FlxColor.RED;
		buttonDelete.normalStyle.textColor = FlxColor.WHITE;
		tab_group.add(buttonDelete);
	}

	function showOutput(txt:String, isError:Bool = false)
	{
		outputTxt.color = isError ? FlxColor.RED : FlxColor.WHITE;
		outputTxt.text = txt;
		outputTime = 3;

		if (isError) FlxG.sound.play(Paths.sound('cancelMenu'), 0.4);
		else FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
	}

	var createPopup:FlxSpriteGroup;
	function findUnoccupiedName(prefix = 'sprite')
	{
		var num:Int = 1;
		var name:String = 'unnamed';
		while (true)
		{
			var cantUseName:Bool = false;

			name = prefix + num;
			for (basic in stageSprites)
			{
				if (basic.name == name)
				{
					cantUseName = true;
					break;
				}
			}

			if (cantUseName)
			{
				num++;
				continue;
			}
			break;
		}
		return name;
	}

	function insertMeta(meta:StageEditorMetaSprite, insertOffset:Int = 0, recordUndo:Bool = true)
	{
		var baseIdx:Int = (spriteListRadioGroup.checked >= 0) ? (spriteListRadioGroup.labels.length - spriteListRadioGroup.checked - 1 + insertOffset) : stageSprites.length;
		var num:Int = Std.int(FlxMath.bound(baseIdx, 0, stageSprites.length));
		stageSprites.insert(num, meta);
		if (recordUndo)
			pushUndo({type: UNDO_CREATE, spr: meta, oldX: 0, oldY: 0, newX: 0, newY: 0, oldIdx: -1, newIdx: num});
		updateSpriteListRadio();
		createPopup.visible = createPopup.active = false;
		spriteListRadioGroup.checked = spriteListRadioGroup.labels.length - num - 1;
		updateSelectedUI();
		unsavedProgress = true;
	}

	function spriteCreatePopup()
	{
		createPopup = new FlxSpriteGroup();
		createPopup.cameras = [camHUD];

		var bg:FlxSprite = new FlxSprite().makeGraphic(1, 1, FlxColor.BLACK);
		bg.alpha = 0.7;
		bg.scale.set(300, 240);
		bg.updateHitbox();
		bg.screenCenter();
		createPopup.add(bg);

		var txt:FlxText = new FlxText(0, bg.y + 10, 180, 'New Sprite', 24);
		txt.screenCenter(X);
		txt.alignment = CENTER;
		createPopup.add(txt);

		var btnY = 320;
		var btn:PsychUIButton = new PsychUIButton(0, btnY, 'No Animation', function() loadImage('sprite'));
		btn.screenCenter(X);
		createPopup.add(btn);

		btnY += 50;
		var btn:PsychUIButton = new PsychUIButton(0, btnY, 'Animated', function() loadImage('animatedSprite'));
		btn.screenCenter(X);
		createPopup.add(btn);

		btnY += 50;
		var btn:PsychUIButton = new PsychUIButton(0, btnY, 'Solid Color', function()
		{
			var meta:StageEditorMetaSprite = new StageEditorMetaSprite({type: 'square', scale: [200, 200], name: findUnoccupiedName()}, new ModchartSprite());
			meta.sprite.makeGraphic(1, 1, FlxColor.WHITE);
			meta.sprite.scale.set(200, 200);
			meta.sprite.updateHitbox();
			meta.sprite.setPosition(Math.round(camGame.scroll.x + camGame.width * 0.5 - 100), Math.round(camGame.scroll.y + camGame.height * 0.5 - 100));
			insertMeta(meta);
		});
		btn.screenCenter(X);
		createPopup.add(btn);
		add(createPopup);
		createPopup.visible = createPopup.active = false;
	}

	function updateSpriteListRadio()
	{
		var _sel:String = (spriteListRadioGroup.checkedRadio != null ? spriteListRadioGroup.checkedRadio.label : null);
		var nameList:Array<String> = [];
		for (spr in stageSprites)
		{
			if (spr == null) continue;

			switch (spr.type)
			{
				case 'gf':
					nameList.push('- Girlfriend -');
				case 'boyfriend':
					nameList.push('- Boyfriend -');
				case 'dad':
					nameList.push('- Opponent -');
				default:
					nameList.push(spr.name);
			}
		}
		nameList.reverse();

		spriteListRadioGroup.labels = nameList;
		for (radio in spriteListRadioGroup.radios)
		{
			if (radio.label == _sel)
			{
				spriteListRadioGroup.checkedRadio = radio;
				break;
			}
		}

		final maxNum:Int = 19;
		spriteList_box.resize(250, Std.int(Math.min(maxNum, spriteListRadioGroup.labels.length) * 25 + 35));
	}

	function editorUI()
	{
		UI_box = new PsychUIBox(FlxG.width - 225, 10, 200, 400, ['Meta', 'Data', 'Object']);
		UI_box.cameras = [camHUD];
		UI_box.scrollFactor.set();
		add(UI_box);
		UI_box.selectedName = 'Data';

		UI_stagebox = new PsychUIBox(FlxG.width - 275, 25, 250, 100, ['Stage']);
		UI_stagebox.cameras = [camHUD];
		UI_stagebox.scrollFactor.set();
		add(UI_stagebox);
		UI_box.y += UI_stagebox.y + UI_stagebox.height;

		addDataTab();
		addObjectTab();
		addMetaTab();
		addStageTab();
	}

	var directoryDropDown:PsychUIDropDownMenu;
	var uiInputText:PsychUIInputText;
	var hideGirlfriendCheckbox:PsychUICheckBox;
	var zoomStepper:PsychUINumericStepper;
	var cameraSpeedStepper:PsychUINumericStepper;
	var camDadStepperX:PsychUINumericStepper;
	var camDadStepperY:PsychUINumericStepper;
	var camGfStepperX:PsychUINumericStepper;
	var camGfStepperY:PsychUINumericStepper;
	var camBfStepperX:PsychUINumericStepper;
	var camBfStepperY:PsychUINumericStepper;

	function addDataTab()
	{
		var tab_group = UI_box.getTab('Data').menu;

		var objX = 10;
		var objY = 20;
		tab_group.add(new FlxText(objX, objY - 18, 150, 'Compiled Assets:'));

		var folderList:Array<String> = [''];
		#if sys
		for (folder in FileSystem.readDirectory('assets/'))
			if (FileSystem.isDirectory('assets/$folder') && folder != 'shared' && !Mods.ignoreModFolders.contains(folder))
				folderList.push(folder);
		#end

		var saveButton:PsychUIButton = new PsychUIButton(UI_box.width - 90, UI_box.height - 50, 'Save', function()
		{
			saveData();
		});
		tab_group.add(saveButton);

		directoryDropDown = new PsychUIDropDownMenu(objX, objY, folderList, function(sel:Int, selected:String)
		{
			stageJson.directory = selected;
			saveObjectsToJson();
			FlxTransitionableState.skipNextTransIn = FlxTransitionableState.skipNextTransOut = true;
			MusicBeatState.switchState(new StageEditorState(lastLoadedStage, stageJson));
		});
		directoryDropDown.selectedLabel = stageJson.directory;

		objY += 50;
		tab_group.add(new FlxText(objX, objY - 18, 100, 'UI Style:'));
		uiInputText = new PsychUIInputText(objX, objY, 100, stageJson.stageUI != null ? stageJson.stageUI : '', 8);
		uiInputText.onChange = function(old:String, cur:String) stageJson.stageUI = uiInputText.text;

		objY += 30;
		hideGirlfriendCheckbox = new PsychUICheckBox(objX, objY, 'Hide Girlfriend?', 100);
		hideGirlfriendCheckbox.onClick = function()
		{
			stageJson.hide_girlfriend = hideGirlfriendCheckbox.checked;
			gf.visible = !hideGirlfriendCheckbox.checked;
			if (focusRadioGroup.checked > -1)
			{
				var point = focusOnTarget(focusRadioGroup.labels[focusRadioGroup.checked]);
				camFollow.setPosition(point.x, point.y);
			}
		};
		hideGirlfriendCheckbox.checked = !gf.visible;

		objY += 50;
		tab_group.add(new FlxText(objX, objY - 18, 100, 'Camera Offsets:'));

		objY += 20;
		tab_group.add(new FlxText(objX, objY - 18, 100, 'Opponent:'));

		var cx:Float = 0;
		var cy:Float = 0;
		if (stageJson.camera_opponent != null && stageJson.camera_opponent.length > 1)
		{
			cx = stageJson.camera_opponent[0];
			cy = stageJson.camera_opponent[1];
		}
		camDadStepperX = new PsychUINumericStepper(objX, objY, 50, cx, -10000, 10000, 0);
		camDadStepperY = new PsychUINumericStepper(objX + 80, objY, 50, cy, -10000, 10000, 0);
		camDadStepperX.onValueChange = camDadStepperY.onValueChange = function()
		{
			if (stageJson.camera_opponent == null) stageJson.camera_opponent = [0, 0];
			stageJson.camera_opponent[0] = camDadStepperX.value;
			stageJson.camera_opponent[1] = camDadStepperY.value;
			_updateCamera();
		};

		objY += 40;
		cx = 0;
		cy = 0;
		if (stageJson.camera_girlfriend != null && stageJson.camera_girlfriend.length > 1)
		{
			cx = stageJson.camera_girlfriend[0];
			cy = stageJson.camera_girlfriend[1];
		}
		tab_group.add(new FlxText(objX, objY - 18, 100, 'Girlfriend:'));
		camGfStepperX = new PsychUINumericStepper(objX, objY, 50, cx, -10000, 10000, 0);
		camGfStepperY = new PsychUINumericStepper(objX + 80, objY, 50, cy, -10000, 10000, 0);
		camGfStepperX.onValueChange = camGfStepperY.onValueChange = function()
		{
			if (stageJson.camera_girlfriend == null) stageJson.camera_girlfriend = [0, 0];
			stageJson.camera_girlfriend[0] = camGfStepperX.value;
			stageJson.camera_girlfriend[1] = camGfStepperY.value;
			_updateCamera();
		};

		objY += 40;
		cx = 0;
		cy = 0;
		if (stageJson.camera_boyfriend != null && stageJson.camera_boyfriend.length > 1)
		{
			cx = stageJson.camera_boyfriend[0];
			cy = stageJson.camera_boyfriend[1];
		}
		tab_group.add(new FlxText(objX, objY - 18, 100, 'Boyfriend:'));
		camBfStepperX = new PsychUINumericStepper(objX, objY, 50, cx, -10000, 10000, 0);
		camBfStepperY = new PsychUINumericStepper(objX + 80, objY, 50, cy, -10000, 10000, 0);
		camBfStepperX.onValueChange = camBfStepperY.onValueChange = function()
		{
			if (stageJson.camera_boyfriend == null) stageJson.camera_boyfriend = [0, 0];
			stageJson.camera_boyfriend[0] = camBfStepperX.value;
			stageJson.camera_boyfriend[1] = camBfStepperY.value;
			_updateCamera();
		};

		objY += 50;
		tab_group.add(new FlxText(objX, objY - 18, 100, 'Camera Data:'));
		objY += 20;
		tab_group.add(new FlxText(objX, objY - 18, 100, 'Zoom:'));
		zoomStepper = new PsychUINumericStepper(objX, objY, 0.05, stageJson.defaultZoom, minZoom, maxZoom, 2);
		zoomStepper.onValueChange = function()
		{
			stageJson.defaultZoom = zoomStepper.value;
			FlxG.camera.zoom = stageJson.defaultZoom;
			updateZoomText();
		};

		tab_group.add(new FlxText(objX + 80, objY - 18, 100, 'Speed:'));
		cameraSpeedStepper = new PsychUINumericStepper(objX + 80, objY, 0.1, stageJson.camera_speed != null ? stageJson.camera_speed : 1, 0, 10, 2);
		cameraSpeedStepper.onValueChange = function()
		{
			stageJson.camera_speed = cameraSpeedStepper.value;
			FlxG.camera.followLerp = 0.04 * stageJson.camera_speed;
		};
		FlxG.camera.followLerp = 0.04 * cameraSpeedStepper.value;

		tab_group.add(hideGirlfriendCheckbox);
		tab_group.add(camDadStepperX);
		tab_group.add(camDadStepperY);
		tab_group.add(camGfStepperX);
		tab_group.add(camGfStepperY);
		tab_group.add(camBfStepperX);
		tab_group.add(camBfStepperY);
		tab_group.add(zoomStepper);
		tab_group.add(cameraSpeedStepper);

		tab_group.add(uiInputText);
		tab_group.add(directoryDropDown);
	}

	function _updateCamera()
	{
		if (focusRadioGroup.checked > -1)
		{
			var point = focusOnTarget(focusRadioGroup.labels[focusRadioGroup.checked]);
			camFollow.setPosition(point.x, point.y);
		}
	}

	inline function updateZoomText():Void
	{
		if (zoomTxt != null)
			zoomTxt.text = 'Zoom: ' + FlxMath.roundDecimal(camGame.zoom, 2) + 'x';
	}

	var colorInputText:PsychUIInputText;
	var nameInputText:PsychUIInputText;
	var imgTxt:FlxText;

	var scaleStepperX:PsychUINumericStepper;
	var scaleStepperY:PsychUINumericStepper;
	var scrollStepperX:PsychUINumericStepper;
	var scrollStepperY:PsychUINumericStepper;
	var angleStepper:PsychUINumericStepper;
	var alphaStepper:PsychUINumericStepper;

	var antialiasingCheckbox:PsychUICheckBox;
	var flipXCheckBox:PsychUICheckBox;
	var flipYCheckBox:PsychUICheckBox;
	var lowQualityCheckbox:PsychUICheckBox;
	var highQualityCheckbox:PsychUICheckBox;

	function getSelected(blockReserved:Bool = true)
	{
		var selected:Int = spriteListRadioGroup.checked;
		if (selected >= 0)
		{
			var spr = stageSprites[spriteListRadioGroup.labels.length - selected - 1];
			if (spr != null && (!blockReserved || !StageData.reservedNames.contains(spr.type)))
				return spr;
		}
		return null;
	}

	function addObjectTab()
	{
		var tab_group = UI_box.getTab('Object').menu;

		var objX = 10;
		var objY = 30;
		tab_group.add(new FlxText(objX, objY - 18, 150, 'Name (for Lua/HScript):'));
		nameInputText = new PsychUIInputText(objX, objY, 120, '', 8);
		nameInputText.customFilterPattern = ~/[^a-zA-Z0-9_\-]*/g;
		nameInputText.onChange = function(old:String, cur:String)
		{
			var selected = getSelected();
			if (selected != null)
			{
				var changedName:String = nameInputText.text;
				if (changedName.length < 1)
				{
					showOutput('Sprite name cannot be empty!', true);
					return;
				}

				if (StageData.reservedNames.contains(changedName))
				{
					showOutput('To avoid conflicts, this name cannot be used!', true);
					return;
				}

				for (basic in stageSprites)
				{
					if (selected != basic && basic.name == changedName)
					{
						showOutput('Name "$changedName" is already in use!', true);
						return;
					}
				}

				selected.name = changedName;
				if (spriteListRadioGroup.checkedRadio != null)
					spriteListRadioGroup.checkedRadio.label = selected.name;
				outputTime = 0;
				outputTxt.alpha = 0;
			}
		};
		tab_group.add(nameInputText);

		objY += 35;
		imgTxt = new FlxText(objX, objY - 15, 200, 'Image: ', 8);
		var imgButton:PsychUIButton = new PsychUIButton(objX, objY, 'Change Image', function() loadImage());
		tab_group.add(imgButton);
		tab_group.add(imgTxt);

		var animationsButton:PsychUIButton = new PsychUIButton(objX + 90, objY, 'Animations', function()
		{
			var selected = getSelected();
			if (selected == null) return;

			if (selected.type != 'animatedSprite')
			{
				showOutput('Only Animated Sprites can hold Animation data.', true);
				return;
			}

			destroySubStates = false;
			persistentDraw = false;
			animationEditor.target = selected;
			unsavedProgress = true;
			openSubState(animationEditor);
		});
		tab_group.add(animationsButton);

		objY += 45;
		tab_group.add(new FlxText(objX, objY - 18, 80, 'Color:'));
		colorInputText = new PsychUIInputText(objX, objY, 80, 'FFFFFF', 8);
		colorInputText.filterMode = ONLY_ALPHANUMERIC;
		colorInputText.onChange = function(old:String, cur:String)
		{
			var selected = getSelected();
			if (selected != null)
				selected.color = colorInputText.text;
		};
		tab_group.add(colorInputText);

		function updateScale()
		{
			var selected = getSelected();
			if (selected != null)
				selected.setScale(scaleStepperX.value, scaleStepperY.value);
		}

		objY += 45;
		tab_group.add(new FlxText(objX, objY - 18, 100, 'Scale (X/Y):'));
		scaleStepperX = new PsychUINumericStepper(objX, objY, 0.05, 1, 0.05, 10, 2);
		scaleStepperY = new PsychUINumericStepper(objX + 70, objY, 0.05, 1, 0.05, 10, 2);
		scaleStepperX.onValueChange = scaleStepperY.onValueChange = updateScale;
		tab_group.add(scaleStepperX);
		tab_group.add(scaleStepperY);

		function updateScroll()
		{
			var selected = getSelected();
			if (selected != null)
				selected.setScrollFactor(scrollStepperX.value, scrollStepperY.value);
		}

		objY += 40;
		tab_group.add(new FlxText(objX, objY - 18, 150, 'Scroll Factor (X/Y):'));
		scrollStepperX = new PsychUINumericStepper(objX, objY, 0.05, 1, 0, 10, 2);
		scrollStepperY = new PsychUINumericStepper(objX + 70, objY, 0.05, 1, 0, 10, 2);
		scrollStepperX.onValueChange = scrollStepperY.onValueChange = updateScroll;
		tab_group.add(scrollStepperX);
		tab_group.add(scrollStepperY);

		objY += 40;
		tab_group.add(new FlxText(objX, objY - 18, 80, 'Opacity:'));
		alphaStepper = new PsychUINumericStepper(objX, objY, 0.1, 1, 0, 1, 2, true);
		alphaStepper.onValueChange = function()
		{
			var selected = getSelected();
			if (selected != null)
				selected.alpha = alphaStepper.value;
		};
		tab_group.add(alphaStepper);

		antialiasingCheckbox = new PsychUICheckBox(objX + 90, objY, 'Anti-Aliasing', 80);
		antialiasingCheckbox.onClick = function()
		{
			var selected = getSelected();
			if (selected != null)
			{
				if (selected.type != 'square')
					selected.antialiasing = antialiasingCheckbox.checked;
				else
				{
					antialiasingCheckbox.checked = false;
					selected.antialiasing = false;
				}
			}
		};
		tab_group.add(antialiasingCheckbox);

		objY += 40;
		tab_group.add(new FlxText(objX, objY - 18, 80, 'Angle:'));
		angleStepper = new PsychUINumericStepper(objX, objY, 10, 0, 0, 360, 0);
		angleStepper.onValueChange = function()
		{
			var selected = getSelected();
			if (selected != null)
				selected.angle = angleStepper.value;
		};
		tab_group.add(angleStepper);

		function updateFlip()
		{
			var selected = getSelected();
			if (selected != null)
			{
				if (selected.type != 'square')
				{
					selected.flipX = flipXCheckBox.checked;
					selected.flipY = flipYCheckBox.checked;
				}
				else
				{
					flipXCheckBox.checked = flipYCheckBox.checked = false;
					selected.flipX = selected.flipY = false;
				}
			}
		}

		objY += 25;
		flipXCheckBox = new PsychUICheckBox(objX, objY, 'Flip X', 60);
		flipXCheckBox.onClick = updateFlip;
		flipYCheckBox = new PsychUICheckBox(objX + 90, objY, 'Flip Y', 60);
		flipYCheckBox.onClick = updateFlip;
		tab_group.add(flipXCheckBox);
		tab_group.add(flipYCheckBox);

		objY += 45;
		function recalcFilter()
		{
			var selected = getSelected();
			if (selected != null)
			{
				var filt = 0;
				if (lowQualityCheckbox.checked) filt |= LOW_QUALITY;
				if (highQualityCheckbox.checked) filt |= HIGH_QUALITY;
				selected.filters = filt;
			}
		};
		tab_group.add(new FlxText(objX + 60, objY - 18, 100, 'Visible in:'));
		lowQualityCheckbox = new PsychUICheckBox(objX, objY, 'Low Quality', 70);
		highQualityCheckbox = new PsychUICheckBox(objX + 90, objY, 'High Quality', 70);
		lowQualityCheckbox.onClick = recalcFilter;
		highQualityCheckbox.onClick = recalcFilter;
		tab_group.add(lowQualityCheckbox);
		tab_group.add(highQualityCheckbox);
	}

	var oppDropdown:PsychUIDropDownMenu;
	var gfDropdown:PsychUIDropDownMenu;
	var plDropdown:PsychUIDropDownMenu;
	function addMetaTab()
	{
		var tab_group = UI_box.getTab('Meta').menu;

		var characterList = Mods.mergeAllTextsNamed('data/characterList.txt');
		var foldersToCheck:Array<String> = Mods.directoriesWithFile(Paths.getSharedPath(), 'characters/');
		for (folder in foldersToCheck)
			for (file in FileSystem.readDirectory(folder))
				if (file.toLowerCase().endsWith('.json'))
				{
					var charToCheck:String = file.substr(0, file.length - 5);
					if (!characterList.contains(charToCheck))
						characterList.push(charToCheck);
				}

		if (characterList.length < 1) characterList.push('');

		var objX = 10;
		var objY = 20;

		var openPreloadButton:PsychUIButton = new PsychUIButton(objX, objY, 'Preload List', function()
		{
			var lockedList:Array<String> = [];
			var currentMap:Map<String, LoadFilters> = [];
			for (spr in stageSprites)
			{
				if (spr == null || StageData.reservedNames.contains(spr.type)) continue;

				switch (spr.type)
				{
					case 'sprite', 'animatedSprite':
						if (spr.image != null && spr.image.length > 0 && !lockedList.contains(spr.image))
							lockedList.push(spr.image);
				}
			}

			if (stageJson.preload != null)
			{
				for (field in Reflect.fields(stageJson.preload))
				{
					if (!currentMap.exists(field) && !lockedList.contains(field))
						currentMap.set(field, Reflect.field(stageJson.preload, field));
				}
			}

			destroySubStates = true;
			openSubState(new PreloadListSubState(function(newSave:Map<String, LoadFilters>)
			{
				var len:Int = 0;
				for (name in newSave.keys())
					len++;

				stageJson.preload = {};
				for (key => value in newSave)
					Reflect.setField(stageJson.preload, key, value);
				unsavedProgress = true;
				showOutput('Saved new Preload List with $len files/folders!');
			}, lockedList, currentMap));
		});

		function setMetaData(data:String, char:String)
		{
			if (stageJson._editorMeta == null) stageJson._editorMeta = {dad: 'dad', gf: 'gf', boyfriend: 'bf'};
			Reflect.setField(stageJson._editorMeta, data, char);
		}

		objY += 60;
		oppDropdown = new PsychUIDropDownMenu(objX, objY, characterList, function(sel:Int, selected:String)
		{
			if (selected == null || selected.length < 1) return;
			dad.changeCharacter(selected);
			setMetaData('dad', selected);
			repositionDad();
		});
		oppDropdown.selectedLabel = dad.curCharacter;

		objY += 60;
		gfDropdown = new PsychUIDropDownMenu(objX, objY, characterList, function(sel:Int, selected:String)
		{
			if (selected == null || selected.length < 1) return;
			gf.changeCharacter(selected);
			setMetaData('gf', selected);
			repositionGirlfriend();
		});
		gfDropdown.selectedLabel = gf.curCharacter;

		objY += 60;
		plDropdown = new PsychUIDropDownMenu(objX, objY, characterList, function(sel:Int, selected:String)
		{
			if (selected == null || selected.length < 1) return;
			boyfriend.changeCharacter(selected);
			setMetaData('boyfriend', selected);
			repositionBoyfriend();
		});
		plDropdown.selectedLabel = boyfriend.curCharacter;

		tab_group.add(openPreloadButton);
		tab_group.add(new FlxText(plDropdown.x, plDropdown.y - 18, 100, 'Player:'));
		tab_group.add(plDropdown);
		tab_group.add(new FlxText(gfDropdown.x, gfDropdown.y - 18, 100, 'Girlfriend:'));
		tab_group.add(gfDropdown);
		tab_group.add(new FlxText(oppDropdown.x, oppDropdown.y - 18, 100, 'Opponent:'));
		tab_group.add(oppDropdown);
	}

	var stageDropDown:PsychUIDropDownMenu;
	function addStageTab()
	{
		var tab_group = UI_stagebox.getTab('Stage').menu;
		var reloadStage:PsychUIButton = new PsychUIButton(140, 10, 'Reload', function()
		{
			#if DISCORD_ALLOWED
			DiscordClient.changePresence('Stage Editor', 'Stage: ' + lastLoadedStage);
			#end

			stageJson = StageData.getStageFile(lastLoadedStage);
			unsavedProgress = false;
			updateSpriteList();
			updateStageDataUI();
			reloadCharacters();
			reloadStageDropDown();
			showOutput('Reloaded stage: $lastLoadedStage');
		});

		var dummyStage:PsychUIButton = new PsychUIButton(140, 40, 'Load Template', function()
		{
			#if DISCORD_ALLOWED
			DiscordClient.changePresence('Stage Editor', 'New Stage');
			#end

			stageJson = StageData.dummy();
			unsavedProgress = false;
			updateSpriteList();
			updateStageDataUI();
			reloadCharacters();
			showOutput('Loaded template');
		});
		dummyStage.normalStyle.bgColor = FlxColor.RED;
		dummyStage.normalStyle.textColor = FlxColor.WHITE;

		stageDropDown = new PsychUIDropDownMenu(10, 30, [''], function(sel:Int, selected:String)
		{
			var characterPath:String = 'stages/$selected.json';
			var path:String = Paths.getPath(characterPath, TEXT, null, true);
			#if MODS_ALLOWED
			if (FileSystem.exists(path))
			#else
			if (Assets.exists(path))
			#end
			{
				stageJson = StageData.getStageFile(selected);
				lastLoadedStage = selected;
				unsavedProgress = false;
				#if DISCORD_ALLOWED
				DiscordClient.changePresence('Stage Editor', 'Stage: ' + lastLoadedStage);
				#end
				updateSpriteList();
				updateStageDataUI();
				reloadCharacters();
				reloadStageDropDown();
				showOutput('Loaded stage: $selected');
			}
			else
			{
				FlxG.sound.play(Paths.sound('cancelMenu'));
				reloadStageDropDown();
			}
		});
		reloadStageDropDown();

		tab_group.add(new FlxText(stageDropDown.x, stageDropDown.y - 18, 60, 'Stage:'));
		tab_group.add(reloadStage);
		tab_group.add(dummyStage);
		tab_group.add(stageDropDown);
	}

	function updateStageDataUI()
	{
		uiInputText.text = (stageJson.stageUI != null ? stageJson.stageUI : '');
		hideGirlfriendCheckbox.checked = (stageJson.hide_girlfriend);
		gf.visible = !hideGirlfriendCheckbox.checked;
		zoomStepper.value = FlxG.camera.zoom = stageJson.defaultZoom;
		updateZoomText();

		if (stageJson.camera_speed != null) cameraSpeedStepper.value = stageJson.camera_speed;
		else cameraSpeedStepper.value = 1;
		FlxG.camera.followLerp = 0.04 * cameraSpeedStepper.value;

		if (stageJson.camera_opponent != null && stageJson.camera_opponent.length > 1)
		{
			camDadStepperX.value = stageJson.camera_opponent[0];
			camDadStepperY.value = stageJson.camera_opponent[1];
		}
		else camDadStepperX.value = camDadStepperY.value = 0;

		if (stageJson.camera_girlfriend != null && stageJson.camera_girlfriend.length > 1)
		{
			camGfStepperX.value = stageJson.camera_girlfriend[0];
			camGfStepperY.value = stageJson.camera_girlfriend[1];
		}
		else camGfStepperX.value = camGfStepperY.value = 0;

		if (stageJson.camera_boyfriend != null && stageJson.camera_boyfriend.length > 1)
		{
			camBfStepperX.value = stageJson.camera_boyfriend[0];
			camBfStepperY.value = stageJson.camera_boyfriend[1];
		}
		else camBfStepperX.value = camBfStepperY.value = 0;

		if (focusRadioGroup.checked > -1)
		{
			var point = focusOnTarget(focusRadioGroup.labels[focusRadioGroup.checked]);
			camFollow.setPosition(point.x, point.y);
		}
		loadJsonAssetDirectory();
	}

	function updateSelectedUI()
	{
		posTxt.visible = false;
		var selected = getSelected(false);
		if (selected == null) return;

		var displayX:Float = Math.round(selected.x);
		var displayY:Float = Math.round(selected.y);

		if (Std.isOfType(selected.sprite, Character))
		{
			var char:Character = cast selected.sprite;
			displayX -= char.positionArray[0];
			displayY -= char.positionArray[1];
		}

		posTxt.text = 'X: $displayX\nY: $displayY';
		posTxt.visible = true;

		var obj = getSelected();
		if (obj == null) return;

		colorInputText.text = obj.color;
		nameInputText.text = obj.name;
		imgTxt.text = 'Image: ' + obj.image;

		if (obj.type != 'square')
		{
			scaleStepperX.decimals = scaleStepperY.decimals = 2;
			scaleStepperX.max = scaleStepperY.max = 10;
			scaleStepperX.min = scaleStepperY.min = 0.05;
			scaleStepperX.step = scaleStepperY.step = 0.05;
		}
		else
		{
			scaleStepperX.decimals = scaleStepperY.decimals = 0;
			scaleStepperX.max = scaleStepperY.max = 10000;
			scaleStepperX.min = scaleStepperY.min = 50;
			scaleStepperX.step = scaleStepperY.step = 50;
		}
		scaleStepperX.value = obj.scale[0];
		scaleStepperY.value = obj.scale[1];
		scrollStepperX.value = obj.scroll[0];
		scrollStepperY.value = obj.scroll[1];
		angleStepper.value = obj.angle;
		alphaStepper.value = obj.alpha;

		antialiasingCheckbox.checked = obj.antialiasing;
		flipXCheckBox.checked = obj.flipX;
		flipYCheckBox.checked = obj.flipY;
		lowQualityCheckbox.checked = (obj.filters & LOW_QUALITY) == LOW_QUALITY;
		highQualityCheckbox.checked = (obj.filters & HIGH_QUALITY) == HIGH_QUALITY;
	}

	function reloadCharacters()
	{
		if (stageJson._editorMeta != null)
		{
			gf.changeCharacter(stageJson._editorMeta.gf);
			dad.changeCharacter(stageJson._editorMeta.dad);
			boyfriend.changeCharacter(stageJson._editorMeta.boyfriend);
		}
		repositionGirlfriend();
		repositionDad();
		repositionBoyfriend();

		focusRadioGroup.checked = -1;
		FlxG.camera.target = null;
		var point = focusOnTarget('boyfriend');
		FlxG.camera.scroll.set(point.x - FlxG.width / 2, point.y - FlxG.height / 2);
		FlxG.camera.zoom = stageJson.defaultZoom;
		updateZoomText();
		oppDropdown.selectedLabel = dad.curCharacter;
		gfDropdown.selectedLabel = gf.curCharacter;
		plDropdown.selectedLabel = boyfriend.curCharacter;
	}

	function reloadStageDropDown()
	{
		var stageList:Array<String> = [];
		var foldersToCheck:Array<String> = Mods.directoriesWithFile(Paths.getSharedPath(), 'stages/');
		for (folder in foldersToCheck)
			for (file in FileSystem.readDirectory(folder))
				if (file.toLowerCase().endsWith('.json'))
				{
					var stageToCheck:String = file.substr(0, file.length - '.json'.length);
					if (!stageList.contains(stageToCheck))
						stageList.push(stageToCheck);
				}

		if (stageList.length < 1) stageList.push('');
		stageDropDown.list = stageList;
		stageDropDown.selectedLabel = lastLoadedStage;
		directoryDropDown.selectedLabel = stageJson.directory;
	}

	function checkUIOnObject()
	{
		if (UI_box.selectedName == 'Object')
		{
			var selected:Int = spriteListRadioGroup.checked;
			if (selected >= 0)
			{
				var spr = stageSprites[spriteListRadioGroup.labels.length - selected - 1];
				if (spr != null && StageData.reservedNames.contains(spr.type))
					UI_box.selectedName = 'Data';
			}
			else UI_box.selectedName = 'Data';
		}
	}

	function isMouseOverBox(box:PsychUIBox, extraRight:Float = 0):Bool
	{
		if (box == null || !box.visible) return false;
		var w:Float = (box.bg != null ? box.bg.width : box.width) + (box.isMinimized ? 0 : extraRight);
		var h:Float = box.isMinimized ? 20 : (box.bg != null ? box.bg.height : box.height);
		return _uiMouse.x >= box.x && _uiMouse.x <= box.x + w && _uiMouse.y >= box.y && _uiMouse.y <= box.y + h;
	}

	inline function isMouseOverUI():Bool
	{
		if (_uiMouse.y >= FlxG.height - 60) return true;
		if (hudHidden) return false;
		return isMouseOverBox(UI_box) || isMouseOverBox(UI_stagebox) || isMouseOverBox(spriteList_box, 100);
	}

	function pickSpriteAtMouse():StageEditorMetaSprite
	{
		var viewX:Float = (_uiMouse.x - camGame.width * 0.5) / camGame.zoom + camGame.width * 0.5;
		var viewY:Float = (_uiMouse.y - camGame.height * 0.5) / camGame.zoom + camGame.height * 0.5;

		var i:Int = stageSprites.length - 1;
		while (i >= 0)
		{
			var meta:StageEditorMetaSprite = stageSprites[i];
			i--;
			if (meta == null || meta.sprite == null || !meta.visible) continue;
			if (!StageData.reservedNames.contains(meta.type) && (curFilters & meta.filters) == 0) continue;

			var spr:FlxSprite = meta.sprite;
			var lx:Float = viewX + camGame.scroll.x * spr.scrollFactor.x;
			var ly:Float = viewY + camGame.scroll.y * spr.scrollFactor.y;

			var sprX:Float = spr.x - spr.offset.x;
			var sprY:Float = spr.y - spr.offset.y;
			var sprW:Float = Math.abs(spr.frameWidth * spr.scale.x);
			var sprH:Float = Math.abs(spr.frameHeight * spr.scale.y);

			if (lx >= sprX && lx <= sprX + sprW && ly >= sprY && ly <= sprY + sprH)
				return meta;
		}
		return null;
	}

	function setHudVisible(vis:Bool):Void
	{
		hudHidden = !vis;
		UI_box.visible = UI_box.active = vis;
		UI_stagebox.visible = UI_stagebox.active = vis;
		spriteList_box.visible = spriteList_box.active = vis;
		spriteListRadioGroup.visible = spriteListRadioGroup.active = vis;
		if (vis) spriteListRadioGroup.updateRadioItems();
	}

	public function UIEvent(id:String, sender:Dynamic)
	{
		switch (id)
		{
			case PsychUIButton.CLICK_EVENT, PsychUIDropDownMenu.CLICK_EVENT:
				_ignoreMouseThisFrame = true;

			case PsychUIRadioGroup.CLICK_EVENT, PsychUIBox.CLICK_EVENT:
				_ignoreMouseThisFrame = true;
				if (sender == spriteListRadioGroup || sender == UI_box)
					checkUIOnObject();

			case PsychUICheckBox.CLICK_EVENT:
				_ignoreMouseThisFrame = true;
				unsavedProgress = true;

			case PsychUIInputText.CHANGE_EVENT, PsychUINumericStepper.CHANGE_EVENT:
				unsavedProgress = true;
		}
	}

	var outputTime:Float = 0;
	override function update(elapsed:Float)
	{
		FlxG.mouse.getScreenPosition(camHUD, _uiMouse);
		var dxUi:Float = _uiMouse.x - _prevUiX;
		var dyUi:Float = _uiMouse.y - _prevUiY;

		if (createPopup.visible && (FlxG.mouse.justPressedRight || (FlxG.mouse.justPressed && !FlxG.mouse.overlaps(createPopup, camHUD))))
			createPopup.visible = createPopup.active = false;

		for (basic in stageSprites)
			basic.update(curFilters, elapsed);

		super.update(elapsed);

		outputTime = Math.max(0, outputTime - elapsed);
		outputTxt.alpha = outputTime;

		if (helpBg.visible)
		{
			if (FlxG.keys.justPressed.F1 || FlxG.keys.justPressed.ESCAPE)
				helpBg.visible = helpTexts.visible = false;
			_prevUiX = _uiMouse.x;
			_prevUiY = _uiMouse.y;
			_ignoreMouseThisFrame = false;
			return;
		}

		if (PsychUIInputText.focusOn != null)
		{
			ClientPrefs.toggleVolumeKeys(false);
			_prevUiX = _uiMouse.x;
			_prevUiY = _uiMouse.y;
			_ignoreMouseThisFrame = false;
			return;
		}
		ClientPrefs.toggleVolumeKeys(true);

		if (FlxG.keys.justPressed.ESCAPE)
		{
			if (createPopup.visible)
				createPopup.visible = createPopup.active = false;
			else if (hudHidden)
				setHudVisible(true);
			else if (!unsavedProgress)
			{
				MusicBeatState.switchState(new states.editors.MasterEditorMenu());
				FlxG.sound.playMusic(Paths.music('freakyMenu'));
			}
			else openSubState(new ExitConfirmationPrompt());
			_prevUiX = _uiMouse.x;
			_prevUiY = _uiMouse.y;
			_ignoreMouseThisFrame = false;
			return;
		}

		if (FlxG.keys.pressed.CONTROL)
		{
			if (FlxG.keys.justPressed.S)
			{
				if (FlxG.keys.pressed.SHIFT) saveData();
				else quickSaveData();
				_prevUiX = _uiMouse.x;
				_prevUiY = _uiMouse.y;
				_ignoreMouseThisFrame = false;
				return;
			}
			else if (FlxG.keys.justPressed.Z)
			{
				if (FlxG.keys.pressed.SHIFT) performRedo();
				else performUndo();
			}
			else if (FlxG.keys.justPressed.Y)
			{
				performRedo();
			}
			else if (FlxG.keys.justPressed.D)
			{
				duplicateSelectedSprite();
			}
		}

		if (!FlxG.keys.pressed.CONTROL && spriteListRadioGroup.labels.length > 0)
		{
			if (FlxG.keys.justPressed.W)
			{
				flushArrowUndo();
				spriteListRadioGroup.checked = FlxMath.wrap(spriteListRadioGroup.checked - 1, 0, spriteListRadioGroup.labels.length - 1);
				checkUIOnObject();
				updateSelectedUI();
			}
			else if (FlxG.keys.justPressed.S)
			{
				flushArrowUndo();
				spriteListRadioGroup.checked = FlxMath.wrap(spriteListRadioGroup.checked + 1, 0, spriteListRadioGroup.labels.length - 1);
				checkUIOnObject();
				updateSelectedUI();
			}
		}

		if (FlxG.keys.justPressed.LBRACKET) moveSelectedLayer(-1);
		else if (FlxG.keys.justPressed.RBRACKET) moveSelectedLayer(1);

		if (FlxG.keys.justPressed.DELETE || FlxG.keys.justPressed.BACKSPACE)
			deleteSelectedSprite();

		if (FlxG.keys.justPressed.ONE) focusCameraTarget(0);
		else if (FlxG.keys.justPressed.TWO) focusCameraTarget(1);
		else if (FlxG.keys.justPressed.THREE) focusCameraTarget(2);

		if (FlxG.keys.justPressed.F1)
			helpBg.visible = helpTexts.visible = true;

		#if FLX_DEBUG
		if (FlxG.keys.justPressed.F3 || FlxG.keys.justPressed.H)
		#else
		if (FlxG.keys.justPressed.F2 || FlxG.keys.justPressed.H)
		#end
			setHudVisible(hudHidden);

		if (FlxG.keys.justPressed.F12)
			showSelectionQuad = !showSelectionQuad;

		var overUI:Bool = createPopup.visible || isMouseOverUI();
		var shiftMult:Float = FlxG.keys.pressed.SHIFT ? 4 : 1;
		var ctrlMult:Float = FlxG.keys.pressed.CONTROL ? 0.25 : 1;

		var camX:Float = 0;
		var camY:Float = 0;
		var camMove:Float = elapsed * 500 * shiftMult * ctrlMult;
		if (FlxG.keys.pressed.J) camX -= camMove;
		if (FlxG.keys.pressed.K) camY += camMove;
		if (FlxG.keys.pressed.L) camX += camMove;
		if (FlxG.keys.pressed.I) camY -= camMove;

		if (!overUI && FlxG.mouse.justPressedMiddle)
			_isPanning = true;
		if (_isPanning)
		{
			if (FlxG.mouse.pressedMiddle)
			{
				camX -= dxUi / camGame.zoom;
				camY -= dyUi / camGame.zoom;
			}
			else _isPanning = false;
		}

		if (camX != 0 || camY != 0)
		{
			camGame.scroll.x += camX;
			camGame.scroll.y += camY;
			if (camGame.target != null) camGame.target = null;
			if (focusRadioGroup.checked > -1) focusRadioGroup.checked = -1;
		}

		var lastZoom:Float = camGame.zoom;
		if (FlxG.keys.justPressed.R && !FlxG.keys.pressed.CONTROL)
		{
			camGame.zoom = stageJson.defaultZoom;
			if (FlxG.keys.pressed.SHIFT)
			{
				camGame.target = null;
				focusRadioGroup.checked = -1;
				var pt = focusOnTarget('boyfriend');
				camGame.scroll.set(pt.x - FlxG.width / 2, pt.y - FlxG.height / 2);
			}
		}
		else if (!overUI && FlxG.mouse.wheel != 0)
		{
			var oldZoom:Float = camGame.zoom;
			var newZoom:Float = FlxMath.bound(oldZoom * Math.pow(1.15, FlxG.mouse.wheel), minZoom, maxZoom);
			if (newZoom != oldZoom)
			{
				var relX:Float = _uiMouse.x - camGame.width * 0.5;
				var relY:Float = _uiMouse.y - camGame.height * 0.5;
				camGame.zoom = newZoom;
				camGame.scroll.x += relX * (1 / oldZoom - 1 / newZoom);
				camGame.scroll.y += relY * (1 / oldZoom - 1 / newZoom);
			}
		}
		else if (FlxG.keys.pressed.E && camGame.zoom < maxZoom)
			camGame.zoom = Math.min(maxZoom, camGame.zoom + elapsed * camGame.zoom * shiftMult * ctrlMult);
		else if (FlxG.keys.pressed.Q && camGame.zoom > minZoom)
			camGame.zoom = Math.max(minZoom, camGame.zoom - elapsed * camGame.zoom * shiftMult * ctrlMult);

		if (lastZoom != camGame.zoom)
			updateZoomText();

		if (!overUI && !_ignoreMouseThisFrame && FlxG.mouse.justPressed)
		{
			var picked = pickSpriteAtMouse();
			if (picked != null)
				selectMetaSprite(picked);
		}

		var moveShift:Float = FlxG.keys.pressed.SHIFT ? 4 : 1;
		var moveCtrl:Float = FlxG.keys.pressed.CONTROL ? 0.2 : 1;
		var stepPx:Float = 5 * moveShift * moveCtrl;
		var moveKeysP = [FlxG.keys.justPressed.LEFT, FlxG.keys.justPressed.RIGHT, FlxG.keys.justPressed.UP, FlxG.keys.justPressed.DOWN];
		var moveKeys = [FlxG.keys.pressed.LEFT, FlxG.keys.pressed.RIGHT, FlxG.keys.pressed.UP, FlxG.keys.pressed.DOWN];

		var moveX:Float = 0;
		var moveY:Float = 0;
		if (moveKeysP.contains(true))
		{
			var cur = getSelected(false);
			if (!_arrowDragging && cur != null)
			{
				_arrowDragging = true;
				_arrowSpr = cur;
				_arrowStartX = cur.x;
				_arrowStartY = cur.y;
			}
			moveX += ((moveKeysP[1] ? 1 : 0) - (moveKeysP[0] ? 1 : 0)) * stepPx;
			moveY += ((moveKeysP[3] ? 1 : 0) - (moveKeysP[2] ? 1 : 0)) * stepPx;
		}

		if (moveKeys.contains(true))
		{
			_holdingArrowsTime += elapsed;
			if (_holdingArrowsTime > 0.4)
			{
				_holdingArrowsElapsed += elapsed;
				while (_holdingArrowsElapsed > (1 / 60))
				{
					moveX += ((moveKeys[1] ? 1 : 0) - (moveKeys[0] ? 1 : 0)) * stepPx;
					moveY += ((moveKeys[3] ? 1 : 0) - (moveKeys[2] ? 1 : 0)) * stepPx;
					_holdingArrowsElapsed -= (1 / 60);
				}
			}
		}
		else
		{
			_holdingArrowsTime = 0;
			_holdingArrowsElapsed = 0;
			flushArrowUndo();
		}

		if (moveX != 0 || moveY != 0)
		{
			var spr = getSelected(false);
			if (spr != null)
				applySpritePos(spr, Math.round(spr.x + moveX), Math.round(spr.y + moveY));
		}

		if (!overUI && FlxG.mouse.justPressedRight)
		{
			var spr = getSelected(false);
			if (spr != null)
			{
				_isDraggingSprite = true;
				_dragSpr = spr;
				_dragAccX = spr.x;
				_dragAccY = spr.y;
				_dragStartX = spr.x;
				_dragStartY = spr.y;
			}
		}
		if (_isDraggingSprite)
		{
			if (FlxG.mouse.pressedRight && _dragSpr != null)
			{
				if (dxUi != 0 || dyUi != 0)
				{
					var dragMult:Float = (1.0 / camGame.zoom) * (FlxG.keys.pressed.SHIFT ? 2.0 : 1.0) * ctrlMult;
					_dragAccX += dxUi * dragMult;
					_dragAccY += dyUi * dragMult;
					var rx:Float = Math.round(_dragAccX);
					var ry:Float = Math.round(_dragAccY);
					if (rx != _dragSpr.x || ry != _dragSpr.y)
						applySpritePos(_dragSpr, rx, ry);
				}
			}
			else
			{
				if (_dragSpr != null && (_dragSpr.x != _dragStartX || _dragSpr.y != _dragStartY))
				{
					pushUndo({
						type: UNDO_MOVE,
						spr: _dragSpr,
						oldX: _dragStartX,
						oldY: _dragStartY,
						newX: _dragSpr.x,
						newY: _dragSpr.y,
						oldIdx: -1,
						newIdx: -1
					});
				}
				_isDraggingSprite = false;
				_dragSpr = null;
			}
		}

		_prevUiX = _uiMouse.x;
		_prevUiY = _uiMouse.y;
		_ignoreMouseThisFrame = false;
	}

	var curFilters:LoadFilters = (LOW_QUALITY) | (HIGH_QUALITY);
	override function draw()
	{
		if (persistentDraw || subState == null)
		{
			for (basic in stageSprites)
				if (basic.visible)
					basic.draw(curFilters);

			if (showSelectionQuad && spriteListRadioGroup.checkedRadio != null)
			{
				var spr = stageSprites[spriteListRadioGroup.labels.length - spriteListRadioGroup.checked - 1];
				if (spr != null) drawDebugOnCamera(spr.sprite);
			}
		}

		super.draw();
	}

	function focusOnTarget(target:String)
	{
		var focusPoint:FlxPoint = FlxPoint.weak(0, 0);
		switch (target)
		{
			case 'boyfriend':
				focusPoint.x += boyfriend.getMidpoint().x - boyfriend.cameraPosition[0] - 100;
				focusPoint.y += boyfriend.getMidpoint().y + boyfriend.cameraPosition[1] - 100;
				if (stageJson.camera_boyfriend != null && stageJson.camera_boyfriend.length > 1)
				{
					focusPoint.x += stageJson.camera_boyfriend[0];
					focusPoint.y += stageJson.camera_boyfriend[1];
				}
			case 'dad':
				focusPoint.x += dad.getMidpoint().x + dad.cameraPosition[0] + 150;
				focusPoint.y += dad.getMidpoint().y + dad.cameraPosition[1] - 100;
				if (stageJson.camera_opponent != null && stageJson.camera_opponent.length > 1)
				{
					focusPoint.x += stageJson.camera_opponent[0];
					focusPoint.y += stageJson.camera_opponent[1];
				}
			case 'gf':
				if (gf.visible)
				{
					focusPoint.x += gf.getMidpoint().x + gf.cameraPosition[0];
					focusPoint.y += gf.getMidpoint().y + gf.cameraPosition[1];
				}

				if (stageJson.camera_girlfriend != null && stageJson.camera_girlfriend.length > 1)
				{
					focusPoint.x += stageJson.camera_girlfriend[0];
					focusPoint.y += stageJson.camera_girlfriend[1];
				}
		}
		return focusPoint;
	}

	function repositionGirlfriend()
	{
		gf.setPosition(stageJson.girlfriend[0], stageJson.girlfriend[1]);
		gf.x += gf.positionArray[0];
		gf.y += gf.positionArray[1];
	}

	function repositionDad()
	{
		dad.setPosition(stageJson.opponent[0], stageJson.opponent[1]);
		dad.x += dad.positionArray[0];
		dad.y += dad.positionArray[1];
	}

	function repositionBoyfriend()
	{
		boyfriend.setPosition(stageJson.boyfriend[0], stageJson.boyfriend[1]);
		boyfriend.x += boyfriend.positionArray[0];
		boyfriend.y += boyfriend.positionArray[1];
	}

	public function drawDebugOnCamera(spr:FlxSprite):Void
	{
		if (spr == null || !spr.isOnScreen(FlxG.camera))
			return;

		var lineSize:Int = Std.int(Math.max(2, Math.floor(3 / FlxG.camera.zoom)));

		var sprX:Float = spr.x - spr.offset.x;
		var sprY:Float = spr.y - spr.offset.y;
		var sprWidth:Int = Std.int(Math.abs(spr.frameWidth * spr.scale.x));
		var sprHeight:Int = Std.int(Math.abs(spr.frameHeight * spr.scale.y));
		for (num => sel in selectionSprites.members)
		{
			sel.x = sprX;
			sel.y = sprY;
			switch (num)
			{
				case 0:
					sel.setGraphicSize(sprWidth, lineSize);
				case 1:
					sel.setGraphicSize(sprWidth, lineSize);
					sel.y += sprHeight - lineSize;
				case 2:
					sel.setGraphicSize(lineSize, sprHeight);
				case 3:
					sel.setGraphicSize(lineSize, sprHeight);
					sel.x += sprWidth - lineSize;
			}
			sel.updateHitbox();
			sel.scrollFactor.set(spr.scrollFactor.x, spr.scrollFactor.y);
		}
		selectionSprites.draw();
	}

	function saveObjectsToJson()
	{
		stageJson.objects = [];
		for (basic in stageSprites)
			stageJson.objects.push(basic.formatToJson());
	}

	function quickSaveData():Void
	{
		#if sys
		saveObjectsToJson();
		var data:String = haxe.Json.stringify(stageJson, '\t');
		if (data.length == 0) return;

		var savePath:String = null;
		var relPath:String = 'stages/$lastLoadedStage.json';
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
				showOutput('Quick Saved: $savePath');
				return;
			}
			catch (e:Dynamic)
			{
				showOutput('Quick save failed: $e', true);
			}
		}
		#end
		saveData();
	}

	var _file:FileReference;
	var _fileMode:Int = 0;

	function cleanupFileRef():Void
	{
		if (_file == null) return;
		if (_fileMode == 1)
		{
			_file.removeEventListener(#if desktop Event.SELECT #else Event.COMPLETE #end, onSaveComplete);
			_file.removeEventListener(Event.CANCEL, onSaveCancel);
			_file.removeEventListener(IOErrorEvent.IO_ERROR, onSaveError);
		}
		else if (_fileMode == 2)
		{
			_file.removeEventListener(#if desktop Event.SELECT #else Event.COMPLETE #end, onLoadComplete);
			_file.removeEventListener(Event.CANCEL, onLoadCancel);
			_file.removeEventListener(IOErrorEvent.IO_ERROR, onLoadError);
		}
		_file = null;
		_fileMode = 0;
	}

	function saveData()
	{
		if (_file != null) return;

		saveObjectsToJson();
		var data = haxe.Json.stringify(stageJson, '\t');
		if (data.length > 0)
		{
			_fileMode = 1;
			_file = new FileReference();
			_file.addEventListener(#if desktop Event.SELECT #else Event.COMPLETE #end, onSaveComplete);
			_file.addEventListener(Event.CANCEL, onSaveCancel);
			_file.addEventListener(IOErrorEvent.IO_ERROR, onSaveError);
			_file.save(data, '$lastLoadedStage.json');
		}
	}

	function onSaveComplete(_):Void
	{
		cleanupFileRef();
		unsavedProgress = false;
		showOutput('Saved: $lastLoadedStage.json');
	}

	function onSaveCancel(_):Void
	{
		cleanupFileRef();
	}

	function onSaveError(_):Void
	{
		cleanupFileRef();
		showOutput('Error saving stage!', true);
	}

	var _makeNewSprite:String = null;
	public function loadImage(onNewSprite:String = null)
	{
		if (_file != null) return;

		_makeNewSprite = onNewSprite;
		_fileMode = 2;
		_file = new FileReference();
		_file.addEventListener(#if desktop Event.SELECT #else Event.COMPLETE #end, onLoadComplete);
		_file.addEventListener(Event.CANCEL, onLoadCancel);
		_file.addEventListener(IOErrorEvent.IO_ERROR, onLoadError);

		final filters = [new FileFilter('PNG (Image)', '*.png'), new FileFilter('XML (Sparrow)', '*.xml'), new FileFilter('JSON (Aseprite)', '*.json'), new FileFilter('TXT (Packer)', '*.txt')];
		_file.browse(#if !mac filters #else [] #end);
	}

	private function onLoadComplete(_):Void
	{
		if (_file == null) return;

		#if sys
		var fullPath:String = null;
		@:privateAccess
		if (_file.__path != null) fullPath = _file.__path;
		cleanupFileRef();

		function loadSprite(imageToLoad:String)
		{
			if (_makeNewSprite != null)
			{
				if (_makeNewSprite == 'animatedSprite' && !Paths.fileExists('images/$imageToLoad.xml', TEXT) &&
					!Paths.fileExists('images/$imageToLoad.json', TEXT) && !Paths.fileExists('images/$imageToLoad.txt', TEXT))
				{
					showOutput('No Animation file found with the same name of the image!', true);
					_makeNewSprite = null;
					return;
				}
				insertMeta(new StageEditorMetaSprite({type: _makeNewSprite, name: findUnoccupiedName()}, new ModchartSprite()));
			}
			var selected = getSelected();
			tryLoadImage(selected, imageToLoad);

			if (_makeNewSprite != null && selected != null)
			{
				selected.sprite.x = Math.round(FlxG.camera.scroll.x + FlxG.width / 2 - selected.sprite.width / 2);
				selected.sprite.y = Math.round(FlxG.camera.scroll.y + FlxG.height / 2 - selected.sprite.height / 2);
				posTxt.visible = true;
				posTxt.text = 'X: ${selected.sprite.x}\nY: ${selected.sprite.y}';
			}
			_makeNewSprite = null;
		}

		if (fullPath != null)
		{
			fullPath = fullPath.replace('\\', '/');
			var exePath = Sys.getCwd().replace('\\', '/');
			if (fullPath.startsWith(exePath))
			{
				fullPath = fullPath.substr(exePath.length);
				if ((fullPath.startsWith('assets/') #if MODS_ALLOWED || fullPath.startsWith('mods/') #end) && fullPath.contains('/images/'))
				{
					loadSprite(fullPath.substring(fullPath.indexOf('/images/') + '/images/'.length, fullPath.lastIndexOf('.')));
					return;
				}
			}

			createPopup.visible = createPopup.active = false;
			#if MODS_ALLOWED
			var modFolder:String = (Mods.currentModDirectory != null && Mods.currentModDirectory.length > 0) ? Paths.mods('${Mods.currentModDirectory}/images/') : Paths.mods('images/');
			openSubState(new BasePrompt(480, 160, 'This file is not inside Psych Engine.', function(state:BasePrompt)
			{
				var txt:FlxText = new FlxText(0, state.bg.y + 60, 460, 'Copy to: "$modFolder"?', 11);
				txt.alignment = CENTER;
				txt.screenCenter(X);
				txt.cameras = state.cameras;
				state.add(txt);

				var btnY = 390;
				var btn:PsychUIButton = new PsychUIButton(0, btnY, 'OK', function()
				{
					var fileName:String = fullPath.substring(fullPath.lastIndexOf('/') + 1, fullPath.lastIndexOf('.'));
					var pathNoExt:String = fullPath.substring(0, fullPath.lastIndexOf('.'));
					function saveFile(ext:String)
					{
						var p1:String = '$pathNoExt.$ext';
						var p2:String = modFolder + '$fileName.$ext';
						if (FileSystem.exists(p1))
							File.saveBytes(p2, File.getBytes(p1));
					}

					FileSystem.createDirectory(modFolder);
					saveFile('png');
					saveFile('xml');
					saveFile('txt');
					saveFile('json');
					loadSprite(fileName);
					state.close();
				});
				btn.normalStyle.bgColor = FlxColor.GREEN;
				btn.normalStyle.textColor = FlxColor.WHITE;
				btn.screenCenter(X);
				btn.x -= 100;
				btn.cameras = state.cameras;
				state.add(btn);

				var btn:PsychUIButton = new PsychUIButton(0, btnY, 'Cancel', function()
				{
					_makeNewSprite = null;
					state.close();
				});
				btn.screenCenter(X);
				btn.x += 100;
				btn.cameras = state.cameras;
				state.add(btn);
			}));
			#else
			showOutput('ERROR! File cannot be used, move it to "assets" and recompile.', true);
			#end
		}
		#else
		cleanupFileRef();
		#end
	}

	function tryLoadImage(spr:StageEditorMetaSprite, imgPath:String)
	{
		if (spr == null || StageData.reservedNames.contains(spr.type) || spr.type == 'square' || imgPath == null) return;

		spr.image = imgPath;
		updateSelectedUI();
	}

	private function onLoadCancel(_):Void
	{
		cleanupFileRef();
		if (_makeNewSprite != null)
		{
			createPopup.visible = createPopup.active = false;
			_makeNewSprite = null;
		}
	}

	private function onLoadError(_):Void
	{
		cleanupFileRef();
		if (_makeNewSprite != null)
		{
			createPopup.visible = createPopup.active = false;
			_makeNewSprite = null;
		}
	}

	override function destroy()
	{
		ClientPrefs.toggleVolumeKeys(true);
		cleanupFileRef();
		clearUndoStacks();
		_uiMouse.put();
		destroySubStates = true;
		if (animationEditor != null) animationEditor.destroy();
		super.destroy();
	}
}

class StageEditorMetaSprite
{
	public var sprite:FlxSprite;
	public var visible(get, set):Bool;
	function get_visible() return sprite.visible;
	function set_visible(v:Bool) return (sprite.visible = v);

	public var type:String;

	public var name:String;
	public var filters:LoadFilters = (LOW_QUALITY) | (HIGH_QUALITY);
	public var x(get, set):Float;
	public var y(get, set):Float;
	public var alpha(get, set):Float;
	public var angle(get, set):Float;
	function get_x() return sprite.x;
	function set_x(v:Float) return (sprite.x = v);
	function get_y() return sprite.y;
	function set_y(v:Float) return (sprite.y = v);
	function get_alpha() return sprite.alpha;
	function set_alpha(v:Float) return (sprite.alpha = v);
	function get_angle() return sprite.angle;
	function set_angle(v:Float) return (sprite.angle = v);

	public var color(default, set):String = 'FFFFFF';
	function set_color(v:String)
	{
		sprite.color = CoolUtil.colorFromString(v);
		return (color = v);
	}
	public var image(default, set):String = 'unknown';
	function set_image(v:String)
	{
		try
		{
			switch (type)
			{
				case 'sprite':
					sprite.loadGraphic(Paths.image(v));
				case 'animatedSprite':
					sprite.frames = Paths.getAtlas(v);
			}
		}
		catch (e:Dynamic) {}
		sprite.updateHitbox();
		return (image = v);
	}

	public var scroll:Array<Float> = [1, 1];
	public function setScrollFactor(scrX:Null<Float> = null, scrY:Null<Float> = null)
	{
		scroll[0] = (scrX != null ? scrX : scroll[0]);
		scroll[1] = (scrY != null ? scrY : scroll[1]);
		sprite.scrollFactor.set(scroll[0], scroll[1]);
	}

	public var scale:Array<Float> = [1, 1];
	public var antialiasing(default, set):Bool = true;
	function set_antialiasing(v:Bool)
	{
		sprite.antialiasing = (v && ClientPrefs.data.antialiasing);
		return (antialiasing = v);
	}

	public function setScale(wid:Null<Float> = null, hei:Null<Float> = null)
	{
		scale[0] = (wid != null ? wid : scale[0]);
		scale[1] = (hei != null ? hei : scale[1]);
		sprite.scale.set(scale[0], scale[1]);
		sprite.updateHitbox();
	}

	public var flipX(get, set):Bool;
	public var flipY(get, set):Bool;
	function get_flipX() return sprite.flipX;
	function set_flipX(v:Bool) return (sprite.flipX = (v && type != 'square'));
	function get_flipY() return sprite.flipY;
	function set_flipY(v:Bool) return (sprite.flipY = (v && type != 'square'));

	public var firstAnimation:String;
	public var animations:Array<AnimArray>;

	public function new(data:Dynamic, spr:FlxSprite)
	{
		this.sprite = spr;
		if (data == null) return;

		this.type = data.type;
		switch (this.type)
		{
			case 'sprite', 'square', 'animatedSprite':
				for (v in ['name', 'image', 'scale', 'scroll', 'color', 'filters', 'antialiasing'])
				{
					var dat:Dynamic = Reflect.field(data, v);
					if (dat != null) Reflect.setField(this, v, dat);
				}

				if (this.type == 'animatedSprite')
				{
					this.animations = data.animations;
					this.firstAnimation = data.firstAnimation;
				}
		}
	}

	public function formatToJson()
	{
		var obj:Dynamic = {type: type};
		switch (type)
		{
			case 'square', 'sprite', 'animatedSprite':
				obj.name = name;
				obj.x = x;
				obj.y = y;
				obj.scale = scale;
				obj.scroll = scroll;
				obj.alpha = alpha;
				obj.angle = angle;
				obj.color = color;
				obj.filters = filters;

				if (type != 'square')
				{
					obj.flipX = flipX;
					obj.flipY = flipY;
					obj.image = image;
					obj.antialiasing = antialiasing;
					if (type == 'animatedSprite')
					{
						obj.animations = animations;
						obj.firstAnimation = firstAnimation;
					}
				}
		}
		return obj;
	}

	public function update(curFilters:LoadFilters, elapsed:Float)
	{
		if ((curFilters & filters) != 0 || StageData.reservedNames.contains(type))
			sprite.update(elapsed);
	}

	public function draw(curFilters:LoadFilters)
	{
		if ((curFilters & filters) != 0 || StageData.reservedNames.contains(type))
			sprite.draw();
	}
}

class StageEditorAnimationSubstate extends MusicBeatSubstate
{
	var originalZoom:Float = 1;
	var originalCamPoint:FlxPoint = FlxPoint.get();
	var originalPosition:FlxPoint = FlxPoint.get();
	var originalCamTarget:FlxObject;
	var originalAlpha:Float = 1;
	public var target:StageEditorMetaSprite;

	var curAnim:Int = 0;
	var animsTxt:FlxText;
	var frameTxt:FlxText;
	var zoomTxt:FlxText;
	var selectedFormat:FlxTextFormat = new FlxTextFormat(FlxColor.LIME);

	var UI_animationbox:PsychUIBox;
	var camHUD:FlxCamera;

	var _uiMouse:FlxPoint = FlxPoint.get();
	var _prevUiX:Float = 0;
	var _prevUiY:Float = 0;
	var _isPanning:Bool = false;
	var _isDraggingOffset:Bool = false;
	var _dragAccX:Float = 0;
	var _dragAccY:Float = 0;
	var _dragStartOff:Array<Int> = null;
	var _dragAnimName:String = '';

	var _arrowDragging:Bool = false;
	var _arrowStartOff:Array<Int> = null;
	var _arrowAnimName:String = '';

	var copiedOffset:Array<Int> = [0, 0];
	var undoStack:Array<StageAnimUndo> = [];
	var redoStack:Array<StageAnimUndo> = [];

	public function new(?hudCam:FlxCamera)
	{
		super();
		camHUD = (hudCam != null) ? hudCam : cast(FlxG.state, StageEditorState).camHUD;

		var grid:FlxBackdrop = new FlxBackdrop(FlxGridOverlay.createGrid(50, 50, 100, 100, true, 0xFFAAAAAA, 0xFF666666));
		add(grid);

		animsTxt = new FlxText(10, 32, 0, '');
		animsTxt.wordWrap = false;
		animsTxt.setFormat(null, 16, FlxColor.WHITE, LEFT, OUTLINE_FAST, FlxColor.BLACK);
		animsTxt.scrollFactor.set();
		animsTxt.borderSize = 1;
		animsTxt.cameras = [camHUD];
		add(animsTxt);

		zoomTxt = new FlxText(0, 16, 240, 'Zoom: 0.5x', 16);
		zoomTxt.setFormat(Paths.font('vcr.ttf'), 16, FlxColor.WHITE, CENTER, OUTLINE_FAST, FlxColor.BLACK);
		zoomTxt.borderSize = 1;
		zoomTxt.scrollFactor.set();
		zoomTxt.screenCenter(X);
		zoomTxt.cameras = [camHUD];
		add(zoomTxt);

		frameTxt = new FlxText(0, 42, 360, '', 16);
		frameTxt.setFormat(null, 16, FlxColor.WHITE, CENTER, OUTLINE_FAST, FlxColor.BLACK);
		frameTxt.borderSize = 1;
		frameTxt.scrollFactor.set();
		frameTxt.screenCenter(X);
		frameTxt.cameras = [camHUD];
		add(frameTxt);

		var tipTxt:FlxText = new FlxText(10, FlxG.height - 24, FlxG.width - 20, 'Wheel: Zoom | MMB: Pan | RMB/Arrows: Offset | Space: Replay | P: Pause | A/D: Frame | ESC: Back', 14);
		tipTxt.setFormat(null, 14, FlxColor.WHITE, CENTER, OUTLINE_FAST, FlxColor.BLACK);
		tipTxt.borderSize = 1;
		tipTxt.scrollFactor.set();
		tipTxt.cameras = [camHUD];
		add(tipTxt);

		UI_animationbox = new PsychUIBox(FlxG.width - 320, 20, 300, 250, ['Animations']);
		UI_animationbox.cameras = [camHUD];
		UI_animationbox.scrollFactor.set();
		add(UI_animationbox);
		addAnimationsUI();

		openCallback = function()
		{
			curAnim = 0;
			undoStack = [];
			redoStack = [];
			originalZoom = FlxG.camera.zoom;
			originalCamPoint.set(FlxG.camera.scroll.x, FlxG.camera.scroll.y);
			originalPosition.set(target.x, target.y);
			originalCamTarget = FlxG.camera.target;
			originalAlpha = target.alpha;
			FlxG.camera.target = null;
			FlxG.camera.zoom = 0.5;
			FlxG.camera.scroll.set(0, 0);
			zoomTxt.text = 'Zoom: 0.5x';

			target.alpha = 1;
			target.sprite.screenCenter();
			add(target.sprite);
			reloadAnimList();
		};

		closeCallback = function()
		{
			FlxG.camera.zoom = originalZoom;
			FlxG.camera.scroll.set(originalCamPoint.x, originalCamPoint.y);
			FlxG.camera.target = originalCamTarget;

			target.x = originalPosition.x;
			target.y = originalPosition.y;
			target.alpha = originalAlpha;
			remove(target.sprite);

			if (target.animations != null && target.animations.length > 0)
			{
				if (target.firstAnimation == null) target.firstAnimation = target.animations[0].anim;
				playAnim(target.firstAnimation, true);
			}
		};
	}

	var animationDropDown:PsychUIDropDownMenu;
	var animationInputText:PsychUIInputText;
	var animationNameInputText:PsychUIInputText;
	var animationIndicesInputText:PsychUIInputText;
	var animationFramerate:PsychUINumericStepper;
	var animationLoopCheckBox:PsychUICheckBox;
	var mainAnimTxt:FlxText;

	function syncAnimFields():Void
	{
		if (target == null || target.animations == null || curAnim < 0 || curAnim >= target.animations.length) return;
		var anim:AnimArray = target.animations[curAnim];
		if (anim == null) return;

		animationDropDown.selectedLabel = anim.anim;
		animationInputText.text = anim.anim;
		animationNameInputText.text = anim.name;
		animationLoopCheckBox.checked = anim.loop;
		animationFramerate.value = anim.fps;
		var indicesStr:String = (anim.indices != null) ? anim.indices.toString() : '[]';
		animationIndicesInputText.text = indicesStr.substr(1, indicesStr.length - 2);
	}

	function selectAnim(idx:Int):Void
	{
		if (target.animations == null || target.animations.length == 0) return;
		flushArrowUndo();
		curAnim = FlxMath.wrap(idx, 0, target.animations.length - 1);
		playAnim(target.animations[curAnim].anim, true);
		updateAnimText();
		syncAnimFields();
	}

	function addAnimationsUI()
	{
		var tab_group = UI_animationbox.getTab('Animations').menu;

		animationInputText = new PsychUIInputText(15, 85, 80, '', 8);
		animationNameInputText = new PsychUIInputText(animationInputText.x, animationInputText.y + 35, 150, '', 8);
		animationIndicesInputText = new PsychUIInputText(animationNameInputText.x, animationNameInputText.y + 40, 250, '', 8);
		animationFramerate = new PsychUINumericStepper(animationInputText.x + 170, animationInputText.y, 1, 24, 0, 240, 0);
		animationLoopCheckBox = new PsychUICheckBox(animationNameInputText.x + 170, animationNameInputText.y - 1, 'Should it Loop?', 100);

		animationDropDown = new PsychUIDropDownMenu(15, animationInputText.y - 55, [''], function(selectedAnimation:Int, pressed:String)
		{
			if (target.animations == null || selectedAnimation < 0 || selectedAnimation >= target.animations.length) return;
			selectAnim(selectedAnimation);
		});

		mainAnimTxt = new FlxText(160, animationDropDown.y - 18, 0, 'Main Anim.: ');
		var initAnimButton:PsychUIButton = new PsychUIButton(160, animationDropDown.y, 'Main Animation', function()
		{
			var anim:AnimArray = target.animations[curAnim];
			if (anim == null) return;

			mainAnimTxt.text = 'Main Anim.: ${anim.anim}';
			target.firstAnimation = anim.anim;
		});
		tab_group.add(mainAnimTxt);
		tab_group.add(initAnimButton);

		var addUpdateButton:PsychUIButton = new PsychUIButton(40, animationIndicesInputText.y + 35, 'Add/Update', function()
		{
			var animKey:String = animationInputText.text.trim();
			if (animKey.length == 0) return;

			var indices:Array<Int> = [];
			var indicesText:String = animationIndicesInputText.text.trim();
			if (indicesText.length > 0)
			{
				for (ind in indicesText.split(','))
				{
					var trimmed:String = ind.trim();
					if (trimmed.contains('-'))
					{
						var split:Array<String> = trimmed.split('-');
						var s:Null<Int> = Std.parseInt(split[0].trim());
						if (s == null || s < 0) s = 0;
						var e:Null<Int> = Std.parseInt(split[1].trim());
						if (e == null || e < s) e = s;
						for (k in s...e + 1) indices.push(k);
					}
					else
					{
						var index:Null<Int> = Std.parseInt(trimmed);
						if (index != null && index > -1) indices.push(index);
					}
				}
			}

			var replaceIdx:Int = -1;
			var lastOffsets:Array<Int> = null;
			var modSpr:ModchartSprite = cast (target.sprite, ModchartSprite);
			for (i in 0...target.animations.length)
			{
				var anim = target.animations[i];
				if (animKey == anim.anim)
				{
					replaceIdx = i;
					lastOffsets = anim.offsets;
					modSpr.animOffsets.remove(animKey);
					target.sprite.animation.remove(animKey);
					break;
				}
			}

			var addedAnim:AnimArray = {
				anim: animKey,
				name: animationNameInputText.text,
				fps: Math.round(animationFramerate.value),
				loop: animationLoopCheckBox.checked,
				indices: indices,
				offsets: lastOffsets
			};

			if (addedAnim.indices != null && addedAnim.indices.length > 0)
				target.sprite.animation.addByIndices(addedAnim.anim, addedAnim.name, addedAnim.indices, '', addedAnim.fps, addedAnim.loop);
			else
				target.sprite.animation.addByPrefix(addedAnim.anim, addedAnim.name, addedAnim.fps, addedAnim.loop);

			if (lastOffsets != null && lastOffsets.length > 1)
				modSpr.addOffset(addedAnim.anim, lastOffsets[0], lastOffsets[1]);

			if (replaceIdx >= 0) target.animations[replaceIdx] = addedAnim;
			else target.animations.push(addedAnim);

			var nextIdx:Int = replaceIdx >= 0 ? replaceIdx : (target.animations.length - 1);
			reloadAnimList(nextIdx);
		});

		var removeButton:PsychUIButton = new PsychUIButton(160, animationIndicesInputText.y + 35, 'Remove', function()
		{
			var animKey:String = animationInputText.text.trim();
			for (anim in target.animations)
			{
				if (animKey == anim.anim)
				{
					var targetSprite:ModchartSprite = cast (target.sprite, ModchartSprite);
					if (targetSprite.animOffsets.exists(anim.anim))
						targetSprite.animOffsets.remove(anim.anim);

					target.animations.remove(anim);
					targetSprite.animation.remove(anim.anim);

					if (target.animations.length < 1)
						target.sprite.animation.curAnim = null;

					var nextIdx:Int = target.animations.length > 0 ? FlxMath.wrap(curAnim, 0, target.animations.length - 1) : 0;
					reloadAnimList(nextIdx);
					break;
				}
			}
		});

		tab_group.add(new FlxText(animationDropDown.x, animationDropDown.y - 18, 0, 'Animations:'));
		tab_group.add(new FlxText(animationInputText.x, animationInputText.y - 18, 0, 'Animation name:'));
		tab_group.add(new FlxText(animationFramerate.x, animationFramerate.y - 18, 0, 'Framerate:'));
		tab_group.add(new FlxText(animationNameInputText.x, animationNameInputText.y - 18, 0, 'Animation Symbol Name/Tag:'));
		tab_group.add(new FlxText(animationIndicesInputText.x, animationIndicesInputText.y - 18, 0, 'ADVANCED - Animation Indices:'));

		tab_group.add(animationInputText);
		tab_group.add(animationNameInputText);
		tab_group.add(animationIndicesInputText);
		tab_group.add(animationFramerate);
		tab_group.add(animationLoopCheckBox);
		tab_group.add(addUpdateButton);
		tab_group.add(removeButton);
		tab_group.add(animationDropDown);
	}

	function reloadAnimList(targetIdx:Int = 0)
	{
		if (target.animations == null) target.animations = [];
		curAnim = target.animations.length > 0 ? Std.int(FlxMath.bound(targetIdx, 0, target.animations.length - 1)) : 0;
		if (target.animations.length > 0)
		{
			if (target.firstAnimation == null || !target.sprite.animation.exists(target.firstAnimation))
				target.firstAnimation = target.animations[0].anim;
			mainAnimTxt.text = 'Main Anim.: ${target.firstAnimation}';
			playAnim(target.animations[curAnim].anim, true);
		}
		else
		{
			target.firstAnimation = null;
			mainAnimTxt.text = '(No Main Animation)';
		}

		updateAnimText();
		reloadAnimationDropDown();
		syncAnimFields();
	}

	function reloadAnimationDropDown()
	{
		var animList:Array<String> = [];
		for (anim in target.animations) animList.push(anim.anim);
		if (animList.length < 1) animList.push('NO ANIMATIONS');

		animationDropDown.list = animList;
		if (target.animations.length > 0 && curAnim < target.animations.length)
			animationDropDown.selectedLabel = target.animations[curAnim].anim;
	}

	function updateAnimText():Void
	{
		animsTxt.removeFormat(selectedFormat);
		var spr:ModchartSprite = cast (target.sprite, ModchartSprite);
		var out:String = '';
		for (num => anim in target.animations)
		{
			if (num > 0) out += '\n';
			var offStr:String = (anim.offsets != null) ? Std.string(spr.animOffsets.get(anim.anim)) : 'No offsets';
			if (num == curAnim)
			{
				var start:Int = out.length;
				out += '> ${anim.anim}: $offStr';
				animsTxt.addFormat(selectedFormat, start, out.length);
			}
			else out += '${anim.anim}: $offStr';
		}
		animsTxt.text = out;
	}

	function playAnim(name:String, force:Bool = false)
	{
		var spr:ModchartSprite = cast (target.sprite, ModchartSprite);
		spr.playAnim(name, force);
		if (spr.animation.curAnim != null) spr.animation.curAnim.paused = false;
		if (!spr.animOffsets.exists(name)) spr.updateHitbox();
	}

	function cloneOff(arr:Array<Int>):Array<Int>
	{
		return (arr != null && arr.length > 1) ? [arr[0], arr[1]] : null;
	}

	function offEqual(a:Array<Int>, b:Array<Int>):Bool
	{
		if (a == null && b == null) return true;
		if (a == null || b == null) return false;
		return a[0] == b[0] && a[1] == b[1];
	}

	function pushAnimUndo(animName:String, oldOff:Array<Int>, newOff:Array<Int>):Void
	{
		if (animName == null || animName == '' || offEqual(oldOff, newOff)) return;
		undoStack.push({anim: animName, oldOff: cloneOff(oldOff), newOff: cloneOff(newOff)});
		if (undoStack.length > 50) undoStack.shift();
		redoStack = [];
	}

	function applyAnimOffset(animName:String, off:Array<Int>):Void
	{
		var idx:Int = -1;
		for (i in 0...target.animations.length)
			if (target.animations[i].anim == animName) { idx = i; break; }
		if (idx < 0) return;

		var spr:ModchartSprite = cast (target.sprite, ModchartSprite);
		if (off == null)
		{
			target.animations[idx].offsets = null;
			spr.animOffsets.remove(animName);
			spr.updateHitbox();
		}
		else
		{
			target.animations[idx].offsets = [off[0], off[1]];
			spr.addOffset(animName, off[0], off[1]);
		}
		if (curAnim != idx)
		{
			curAnim = idx;
			playAnim(animName, true);
			syncAnimFields();
		}
		else if (off != null)
		{
			spr.offset.set(off[0], off[1]);
		}
		updateAnimText();
	}

	function flushArrowUndo():Void
	{
		if (!_arrowDragging) return;
		_arrowDragging = false;
		if (curAnim >= 0 && curAnim < target.animations.length && target.animations[curAnim].anim == _arrowAnimName)
			pushAnimUndo(_arrowAnimName, _arrowStartOff, target.animations[curAnim].offsets);
		_arrowStartOff = null;
	}

	function isMouseOverBox():Bool
	{
		var w:Float = UI_animationbox.bg != null ? UI_animationbox.bg.width : UI_animationbox.width;
		var h:Float = UI_animationbox.isMinimized ? 20 : (UI_animationbox.bg != null ? UI_animationbox.bg.height : UI_animationbox.height);
		return _uiMouse.x >= UI_animationbox.x && _uiMouse.x <= UI_animationbox.x + w && _uiMouse.y >= UI_animationbox.y && _uiMouse.y <= UI_animationbox.y + h;
	}

	final minZoom:Float = 0.25;
	final maxZoom:Float = 2.0;
	var holdingArrowsTime:Float = 0;
	var holdingArrowsElapsed:Float = 0;
	var holdingFrameTime:Float = 0;
	var holdingFrameElapsed:Float = 0;

	override function update(elapsed:Float)
	{
		super.update(elapsed);

		FlxG.mouse.getScreenPosition(camHUD, _uiMouse);
		var dxUi:Float = _uiMouse.x - _prevUiX;
		var dyUi:Float = _uiMouse.y - _prevUiY;

		if (PsychUIInputText.focusOn != null)
		{
			ClientPrefs.toggleVolumeKeys(false);
			if (FlxG.keys.justPressed.ESCAPE) PsychUIInputText.focusOn = null;
			_prevUiX = _uiMouse.x;
			_prevUiY = _uiMouse.y;
			return;
		}
		ClientPrefs.toggleVolumeKeys(true);

		var overUI:Bool = isMouseOverBox();

		if (!overUI && FlxG.mouse.justPressed && target.animations.length > 0)
		{
			var txtW:Float = Math.max(180, animsTxt.textField.textWidth + 12);
			var txtH:Float = animsTxt.textField.textHeight;
			if (_uiMouse.x >= animsTxt.x && _uiMouse.x <= animsTxt.x + txtW && _uiMouse.y >= animsTxt.y && _uiMouse.y <= animsTxt.y + txtH)
			{
				var lineH:Float = txtH / target.animations.length;
				var clickedIdx:Int = Std.int(FlxMath.bound(Math.floor((_uiMouse.y - animsTxt.y) / lineH), 0, target.animations.length - 1));
				selectAnim(clickedIdx);
			}
		}

		if (target.animations.length > 0)
		{
			if (FlxG.keys.justPressed.W && target.animations.length > 1) selectAnim(curAnim - 1);
			else if (FlxG.keys.justPressed.S && target.animations.length > 1) selectAnim(curAnim + 1);
			else if (FlxG.keys.justPressed.SPACE) playAnim(target.animations[curAnim].anim, true);
		}

		var shiftMult:Float = FlxG.keys.pressed.SHIFT ? 4 : 1;
		var shiftMultBig:Float = FlxG.keys.pressed.SHIFT ? 10 : 1;
		var ctrlMult:Float = FlxG.keys.pressed.CONTROL ? 0.25 : 1;

		if (target.sprite.animation.curAnim != null && curAnim < target.animations.length)
		{
			var spr:ModchartSprite = cast (target.sprite, ModchartSprite);
			var curA = target.sprite.animation.curAnim;
			var anim:String = curA.name;
			var changedOffset:Bool = false;

			if (FlxG.keys.justPressed.P)
				curA.paused = !curA.paused;

			if (FlxG.keys.pressed.A || FlxG.keys.pressed.D)
			{
				holdingFrameTime += elapsed;
				if (holdingFrameTime > 0.45) holdingFrameElapsed += elapsed;
			}
			else
			{
				holdingFrameTime = 0;
				holdingFrameElapsed = 0;
			}

			if (curA.numFrames > 0 && (FlxG.keys.justPressed.A || FlxG.keys.justPressed.D || holdingFrameTime > 0.45))
			{
				var isLeft:Bool = (holdingFrameTime > 0.45 && FlxG.keys.pressed.A) || FlxG.keys.justPressed.A;
				curA.paused = true;
				if (holdingFrameTime <= 0.45 || holdingFrameElapsed > 0.08)
				{
					curA.curFrame = FlxMath.wrap(curA.curFrame + Std.int(isLeft ? -shiftMult : shiftMult), 0, curA.numFrames - 1);
					if (holdingFrameElapsed > 0.08) holdingFrameElapsed -= 0.08;
				}
			}

			frameTxt.text = 'Frames: ( ${curA.curFrame} / ${curA.numFrames - 1} )' + (curA.paused ? ' [PAUSED]' : '');

			var moveKeysP = [FlxG.keys.justPressed.LEFT, FlxG.keys.justPressed.RIGHT, FlxG.keys.justPressed.UP, FlxG.keys.justPressed.DOWN];
			var moveKeys = [FlxG.keys.pressed.LEFT, FlxG.keys.pressed.RIGHT, FlxG.keys.pressed.UP, FlxG.keys.pressed.DOWN];
			if (moveKeysP.contains(true))
			{
				if (!_arrowDragging)
				{
					_arrowDragging = true;
					_arrowAnimName = anim;
					_arrowStartOff = cloneOff(target.animations[curAnim].offsets);
				}
				if (spr.animOffsets.get(anim) == null) spr.offset.set(0, 0);
				spr.offset.x += ((moveKeysP[0] ? 1 : 0) - (moveKeysP[1] ? 1 : 0)) * shiftMultBig;
				spr.offset.y += ((moveKeysP[2] ? 1 : 0) - (moveKeysP[3] ? 1 : 0)) * shiftMultBig;
				changedOffset = true;
			}

			if (moveKeys.contains(true))
			{
				holdingArrowsTime += elapsed;
				if (holdingArrowsTime > 0.45)
				{
					holdingArrowsElapsed += elapsed;
					while (holdingArrowsElapsed > (1 / 60))
					{
						if (spr.animOffsets.get(anim) == null) spr.offset.set(0, 0);
						spr.offset.x += ((moveKeys[0] ? 1 : 0) - (moveKeys[1] ? 1 : 0)) * shiftMultBig;
						spr.offset.y += ((moveKeys[2] ? 1 : 0) - (moveKeys[3] ? 1 : 0)) * shiftMultBig;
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

			if (!overUI && FlxG.mouse.justPressedRight)
			{
				_isDraggingOffset = true;
				_dragAnimName = anim;
				_dragStartOff = cloneOff(target.animations[curAnim].offsets);
				if (spr.animOffsets.get(anim) == null) spr.offset.set(0, 0);
				_dragAccX = spr.offset.x;
				_dragAccY = spr.offset.y;
			}
			if (_isDraggingOffset)
			{
				if (FlxG.mouse.pressedRight)
				{
					if (dxUi != 0 || dyUi != 0)
					{
						var dragMult:Float = (1.0 / FlxG.camera.zoom) * (FlxG.keys.pressed.SHIFT ? 2.0 : 1.0) * ctrlMult;
						_dragAccX -= dxUi * dragMult;
						_dragAccY -= dyUi * dragMult;
						var rx:Int = Math.round(_dragAccX);
						var ry:Int = Math.round(_dragAccY);
						if (rx != Std.int(spr.offset.x) || ry != Std.int(spr.offset.y))
						{
							spr.offset.set(rx, ry);
							changedOffset = true;
						}
					}
				}
				else
				{
					_isDraggingOffset = false;
					pushAnimUndo(_dragAnimName, _dragStartOff, target.animations[curAnim].offsets);
				}
			}

			if (FlxG.keys.pressed.CONTROL)
			{
				if (FlxG.keys.justPressed.C)
				{
					var curOff = target.animations[curAnim].offsets;
					copiedOffset = (curOff != null && curOff.length > 1) ? [curOff[0], curOff[1]] : [0, 0];
				}
				else if (FlxG.keys.justPressed.V)
				{
					var prev = cloneOff(target.animations[curAnim].offsets);
					spr.offset.set(copiedOffset[0], copiedOffset[1]);
					changedOffset = true;
					pushAnimUndo(anim, prev, [copiedOffset[0], copiedOffset[1]]);
				}
				else if (FlxG.keys.justPressed.R)
				{
					var prev = cloneOff(target.animations[curAnim].offsets);
					target.animations[curAnim].offsets = null;
					spr.animOffsets.remove(anim);
					spr.updateHitbox();
					pushAnimUndo(anim, prev, null);
					updateAnimText();
				}
				else if (FlxG.keys.justPressed.Z)
				{
					flushArrowUndo();
					if (FlxG.keys.pressed.SHIFT)
					{
						if (redoStack.length > 0)
						{
							var e = redoStack.pop();
							undoStack.push(e);
							applyAnimOffset(e.anim, e.newOff);
						}
					}
					else if (undoStack.length > 0)
					{
						var e = undoStack.pop();
						redoStack.push(e);
						applyAnimOffset(e.anim, e.oldOff);
					}
				}
				else if (FlxG.keys.justPressed.Y && redoStack.length > 0)
				{
					flushArrowUndo();
					var e = redoStack.pop();
					undoStack.push(e);
					applyAnimOffset(e.anim, e.newOff);
				}
			}

			if (changedOffset)
			{
				var offX:Int = Math.round(spr.offset.x);
				var offY:Int = Math.round(spr.offset.y);
				spr.addOffset(anim, offX, offY);
				spr.offset.set(offX, offY);
				target.animations[curAnim].offsets = [offX, offY];
				updateAnimText();
			}
		}
		else
		{
			holdingArrowsTime = 0;
			holdingArrowsElapsed = 0;
			frameTxt.text = 'No Animation';
		}

		var camX:Float = 0;
		var camY:Float = 0;
		var camMove:Float = elapsed * 500 * shiftMult * ctrlMult;
		if (FlxG.keys.pressed.J) camX -= camMove;
		if (FlxG.keys.pressed.K) camY += camMove;
		if (FlxG.keys.pressed.L) camX += camMove;
		if (FlxG.keys.pressed.I) camY -= camMove;

		if (!overUI && FlxG.mouse.justPressedMiddle) _isPanning = true;
		if (_isPanning)
		{
			if (FlxG.mouse.pressedMiddle)
			{
				camX -= dxUi / FlxG.camera.zoom;
				camY -= dyUi / FlxG.camera.zoom;
			}
			else _isPanning = false;
		}

		if (camX != 0 || camY != 0)
		{
			FlxG.camera.scroll.x += camX;
			FlxG.camera.scroll.y += camY;
		}

		var lastZoom:Float = FlxG.camera.zoom;
		if (FlxG.keys.justPressed.R && !FlxG.keys.pressed.CONTROL)
		{
			FlxG.camera.zoom = 0.5;
			FlxG.camera.scroll.set(0, 0);
		}
		else if (!overUI && FlxG.mouse.wheel != 0)
		{
			var oldZoom:Float = FlxG.camera.zoom;
			var newZoom:Float = FlxMath.bound(oldZoom * Math.pow(1.15, FlxG.mouse.wheel), minZoom, maxZoom);
			if (newZoom != oldZoom)
			{
				var relX:Float = _uiMouse.x - FlxG.camera.width * 0.5;
				var relY:Float = _uiMouse.y - FlxG.camera.height * 0.5;
				FlxG.camera.zoom = newZoom;
				FlxG.camera.scroll.x += relX * (1 / oldZoom - 1 / newZoom);
				FlxG.camera.scroll.y += relY * (1 / oldZoom - 1 / newZoom);
			}
		}
		else if (FlxG.keys.pressed.E && FlxG.camera.zoom < maxZoom)
			FlxG.camera.zoom = Math.min(maxZoom, FlxG.camera.zoom + elapsed * FlxG.camera.zoom * shiftMult * ctrlMult);
		else if (FlxG.keys.pressed.Q && FlxG.camera.zoom > minZoom)
			FlxG.camera.zoom = Math.max(minZoom, FlxG.camera.zoom - elapsed * FlxG.camera.zoom * shiftMult * ctrlMult);

		if (lastZoom != FlxG.camera.zoom)
			zoomTxt.text = 'Zoom: ' + FlxMath.roundDecimal(FlxG.camera.zoom, 2) + 'x';

		if (FlxG.keys.justPressed.ESCAPE)
		{
			flushArrowUndo();
			persistentDraw = true;
			close();
		}

		_prevUiX = _uiMouse.x;
		_prevUiY = _uiMouse.y;
	}

	override function destroy()
	{
		originalCamPoint.put();
		originalPosition.put();
		_uiMouse.put();
		super.destroy();
	}
}