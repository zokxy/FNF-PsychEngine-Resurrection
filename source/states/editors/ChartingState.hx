package states.editors;

import flixel.FlxSubState;
import flixel.util.FlxSave;
import flixel.util.FlxSort;
import flixel.util.FlxSpriteUtil;
import flixel.util.FlxStringUtil;
import flixel.util.FlxDestroyUtil;
import flixel.input.keyboard.FlxKey;

import lime.utils.Assets;
import lime.media.AudioBuffer;

import flash.media.Sound;
import flash.geom.Rectangle;

import haxe.Json;
import haxe.Exception;
import haxe.io.Bytes;

import states.editors.content.MetaNote;
import states.editors.content.VSlice;
import states.editors.content.Prompt;
import states.editors.content.*;

import backend.Song;
import backend.StageData;
import backend.Highscore;
import backend.Difficulty;

import objects.Character;
import objects.HealthIcon;
import objects.Note;
import objects.StrumNote;

using DateTools;

typedef UndoStruct = {
	var action:UndoAction;
	var data:Dynamic;
}

enum abstract UndoAction(String)
{
	var ADD_NOTE = 'Add Note';
	var DELETE_NOTE = 'Delete Note';
	var MOVE_NOTE = 'Move Note';
	var SELECT_NOTE = 'Select Note';
	var EDIT_EVENT = 'Edit Event';
}

enum abstract ChartingTheme(String)
{
	var LIGHT = 'light';
	var DARK = 'dark';
	var DEFAULT = 'default';
	var VSLICE = 'vslice';
	var CUSTOM = 'custom';
}

enum abstract WaveformTarget(String)
{
	var INST = 'inst';
	var PLAYER = 'voc';
	var OPPONENT = 'opp';
	var PER_LINE = 'per_line';
	var CUSTOM = 'custom';
}

class ChartingState extends MusicBeatState implements PsychUIEventHandler.PsychUIEvent
{
	public static final defaultEvents:Array<Array<String>> =
	[
		['', "Nothing. Yep, that's right."], //Always leave this one empty pls
		['Dadbattle Spotlight', "Used in Dad Battle,\nValue 1: 0/1 = ON/OFF,\n2 = Target Dad\n3 = Target BF"],
		['Hey!', "Plays the \"Hey!\" animation from Bopeebo,\nValue 1: BF = Only Boyfriend, GF = Only Girlfriend,\nSomething else = Both.\nValue 2: Custom animation duration,\nleave it blank for 0.6s"],
		['Set GF Speed', "Sets GF head bopping speed,\nValue 1: 1 = Normal speed,\n2 = 1/2 speed, 4 = 1/4 speed etc.\nUsed on Fresh during the beatbox parts.\n\nWarning: Value must be integer!"],
		['Philly Glow', "Exclusive to Week 3\nValue 1: 0/1/2 = OFF/ON/Reset Gradient\n \nNo, i won't add it to other weeks."],
		['Kill Henchmen', "For Mom's songs, don't use this please, i love them :("],
		['Add Camera Zoom', "Used on MILF on that one \"hard\" part\nValue 1: Camera zoom add (Default: 0.015)\nValue 2: UI zoom add (Default: 0.03)\nLeave the values blank if you want to use Default."],
		['BG Freaks Expression', "Should be used only in \"school\" Stage!"],
		['Trigger BG Ghouls', "Should be used only in \"schoolEvil\" Stage!"],
		['Play Animation', "Plays an animation on a Character,\nonce the animation is completed,\nthe animation changes to Idle\n\nValue 1: Animation to play.\nValue 2: Character (Dad, BF, GF)"],
		['Camera Follow Pos', "Value 1: X\nValue 2: Y\n\nThe camera won't change the follow point\nafter using this, for getting it back\nto normal, leave both values blank."],
		['Alt Idle Animation', "Sets a specified postfix after the idle animation name.\nYou can use this to trigger 'idle-alt' if you set\nValue 2 to -alt\n\nValue 1: Character to set (Dad, BF or GF)\nValue 2: New postfix (Leave it blank to disable)"],
		['Screen Shake', "Value 1: Camera shake\nValue 2: HUD shake\n\nEvery value works as the following example: \"1, 0.05\".\nThe first number (1) is the duration.\nThe second number (0.05) is the intensity."],
		['Change Character', "Value 1: Character to change (Dad, BF, GF)\nValue 2: New character's name"],
		['Change Scroll Speed', "Value 1: Scroll Speed Multiplier (1 is default)\nValue 2: Time it takes to change fully in seconds."],
		['Set Property', "Value 1: Variable name\nValue 2: New value"],
		['Play Sound', "Value 1: Sound file name\nValue 2: Volume (Default: 1), ranges from 0 to 1"]
	];
	
	public static var keysArray:Array<FlxKey> = [ONE, TWO, THREE, FOUR, FIVE, SIX, SEVEN, EIGHT]; //Used for Vortex Editor
	public static var SHOW_EVENT_COLUMN = true;
	public static var GRID_COLUMNS_PER_PLAYER = 4;
	public static var GRID_PLAYERS = 2;
	public static var GRID_SIZE = 40;
	final BACKUP_EXT = '.bkp';

	public var quantizations:Array<Int> = [
		4,
		8,
		12,
		16,
		20,
		24,
		32,
		48,
		64,
		96,
		192
	];
	public var quantColors:Array<FlxColor> = [
		0xFFDF0000,
		0xFF4040CF,
		0xFFAF00AF,
		0xFFFFAF00,
		0xFFFFFFFF,
		0xFFFFA0FF,
		0xFFFF6030,
		0xFF00CFCF,
		0xFF00CF00,
		0xFF9F9F9F,
		0xFF3F3F3F,
	];
	var curQuant(default, set):Int = 16;
	function set_curQuant(v:Int)
	{
		curQuant = v;
		updateVortexColor();
		return curQuant;
	}
	function updateVortexColor()
		vortexIndicator.color = quantColors[Std.int(FlxMath.bound(quantizations.indexOf(curQuant), 0, quantColors.length - 1))];

	var sectionFirstNoteID:Int = 0;
	var sectionFirstEventID:Int = 0;
	var curSec:Int = 0;

	var chartEditorSave:FlxSave;
	var mainBox:PsychUIBox;
	var mainBoxPosition:FlxPoint = FlxPoint.get(920, 40);
	var infoBox:PsychUIBox;
	var infoBoxPosition:FlxPoint = FlxPoint.get(1000, 360);
	var upperBox:PsychUIBox;
	
	var camUI:FlxCamera;

	var prevGridBg:ChartingGridSprite;
	var gridGroup:FlxTypedGroup<ChartingGridSprite> = new FlxTypedGroup<ChartingGridSprite>();
	var iconsGroup:FlxTypedGroup<HealthIcon> = new FlxTypedGroup<HealthIcon>();
	var gridBg:ChartingGridSprite;
	var nextGridBg:ChartingGridSprite;
	var waveformSprite:FlxSprite;
	var scrollY:Float = 0;
	var scrollX:Float = 0;
	
	var zoomList:Array<Float> = [
		0.25,
		0.5,
		1,
		2,
		3,
		4,
		6,
		8,
		12,
		16,
		24
	];
	var curZoom:Float = 1;

	var mustHitIndicator:FlxSprite;
	var eventIcon:FlxSprite;
	var icons:Array<HealthIcon> = [];

	var events:Array<EventMetaNote> = [];
	var notes:Array<MetaNote> = [];

	var behindRenderedNotes:FlxTypedGroup<MetaNote> = new FlxTypedGroup<MetaNote>();
	var curRenderedNotes:FlxTypedGroup<MetaNote> = new FlxTypedGroup<MetaNote>();
	var movingNotes:FlxTypedGroup<MetaNote> = new FlxTypedGroup<MetaNote>();
	var eventLockOverlay:FlxSprite;
	var vortexIndicator:FlxSprite;
	var strumLineNotes:FlxTypedGroup<StrumNote> = new FlxTypedGroup<StrumNote>();
	var dummyArrow:FlxSprite;
	var isMovingNotes:Bool = false;
	var movingNotesLastData:Int = 0;
	var movingNotesLastY:Float = 0;

	var draggingSustainNote:MetaNote = null;
	var uiHidden:Bool = false;
	var _qHoldTime:Float = 0;
	var _qHoldElapsed:Float = 0;
	var _eHoldTime:Float = 0;
	var _eHoldElapsed:Float = 0;
	
	var vocals:FlxSound = new FlxSound();
	var allVoiceTracks:Array<FlxSound> = [];
	var voiceTrackLabels:Array<String> = [];
	var lineVoices:Array<FlxSound> = [];
	var waveformVoiceIndex:Int = 0;
	var opponentVocals:FlxSound = new FlxSound();

	var timeLine:FlxSprite;
	var infoText:FlxText;

	var autoSaveIcon:FlxSprite;
	var outputTxt:FlxText;

	var selectionStart:FlxPoint = FlxPoint.get();
	var selectionBox:FlxSprite;

	var _shouldReset:Bool = true;
	public function new(?shouldReset:Bool = true)
	{
		this._shouldReset = shouldReset;
		super();
	}

	var bg:FlxSprite;
	var theme:ChartingTheme = DEFAULT;

	var copiedNotes:Array<Dynamic> = [];
	var copiedEvents:Array<Dynamic> = [];
	
	var _keysPressedBuffer:Array<Bool> = [];

	var tipBg:FlxSprite;
	var fullTipText:FlxText;
	
	var vortexEnabled:Bool = false;
	var waveformEnabled:Bool = false;
	var waveformTarget:WaveformTarget = INST;

	override function create()
	{
		if(Difficulty.list.length < 1) Difficulty.resetList();
		_keysPressedBuffer.resize(keysArray.length);

		if(_shouldReset) Conductor.songPosition = 0;
		persistentUpdate = false;
		FlxG.mouse.visible = true;
		FlxG.sound.list.add(vocals);
		FlxG.sound.list.add(opponentVocals);

		vocals.autoDestroy = false;
		vocals.looped = true;
		opponentVocals.autoDestroy = false;
		opponentVocals.looped = true;

		initPsychCamera();
		camUI = new FlxCamera();
		camUI.bgColor.alpha = 0;
		FlxG.cameras.add(camUI, false);

		chartEditorSave = new FlxSave();
		chartEditorSave.bind('chart_editor_data', CoolUtil.getSavePath());

		bg = new FlxSprite().loadGraphic(Paths.image('menuDesat'));
		bg.antialiasing = ClientPrefs.data.antialiasing;
		bg.scrollFactor.set();
		add(bg);

		if(chartEditorSave.data.autoSave != null) autoSaveCap = chartEditorSave.data.autoSave;
		if(chartEditorSave.data.backupLimit != null) backupLimit = chartEditorSave.data.backupLimit;
		if(chartEditorSave.data.vortex != null) vortexEnabled = chartEditorSave.data.vortex;

		if(chartEditorSave.data.customBgColor == null) chartEditorSave.data.customBgColor = '303030';
		if(chartEditorSave.data.customGridColors == null || chartEditorSave.data.customGridColors.length < 2)
			chartEditorSave.data.customGridColors = ['DFDFDF', 'BFBFBF'];
		if(chartEditorSave.data.customNextGridColors == null || chartEditorSave.data.customNextGridColors.length < 2)
			chartEditorSave.data.customNextGridColors = ['5F5F5F', '4A4A4A'];
		
		changeTheme(chartEditorSave.data.theme != null ? chartEditorSave.data.theme : DEFAULT, false);

		if(PlayState.SONG == null)
			openNewChart();

		syncGridPlayers();
		add(gridGroup);
		createGrids();

		waveformSprite = new FlxSprite(gridBg.x + (SHOW_EVENT_COLUMN ? GRID_SIZE : 0), 0).makeGraphic(1, 1, 0x00FFFFFF);
		waveformSprite.visible = false;
		add(waveformSprite);

		dummyArrow = new FlxSprite().makeGraphic(1, 1, FlxColor.WHITE);
		dummyArrow.setGraphicSize(GRID_SIZE, GRID_SIZE);
		dummyArrow.updateHitbox();
		add(dummyArrow);

		vortexIndicator = new FlxSprite(gridBg.x - GRID_SIZE, FlxG.height/2).loadGraphic(Paths.image('editors/vortex_indicator'));
		vortexIndicator.setGraphicSize(GRID_SIZE);
		vortexIndicator.updateHitbox();
		vortexIndicator.scrollFactor.set(1, 0);
		vortexIndicator.active = false;
		updateVortexColor();
		add(vortexIndicator);
		add(strumLineNotes);

		add(behindRenderedNotes);
		add(curRenderedNotes);
		add(movingNotes);

		eventLockOverlay = new FlxSprite(gridBg.x, 0).makeGraphic(1, 1, FlxColor.BLACK);
		eventLockOverlay.alpha = 0.6;
		eventLockOverlay.visible = false;
		eventLockOverlay.scale.x = GRID_SIZE;
		eventLockOverlay.updateHitbox();
		add(eventLockOverlay);

		timeLine = new FlxSprite(gridBg.x, 0).makeGraphic(1, 1, FlxColor.WHITE);
		timeLine.setGraphicSize(Std.int(gridBg.width), 4);
		timeLine.updateHitbox();
		timeLine.screenCenter(Y);
		timeLine.scrollFactor.set(1, 0);
		add(timeLine);
		
		vortexIndicator.visible = strumLineNotes.visible = strumLineNotes.active = vortexEnabled;

		if(SHOW_EVENT_COLUMN)
		{
			eventIcon = new FlxSprite(0, 50).loadGraphic(Paths.image('editors/eventIcon'));
			eventIcon.antialiasing = ClientPrefs.data.antialiasing;
			eventIcon.alpha = 0.6;
			eventIcon.setGraphicSize(30, 30);
			eventIcon.updateHitbox();
			eventIcon.scrollFactor.set(1, 0);
			add(eventIcon);
		}

		mustHitIndicator = FlxSpriteUtil.drawTriangle(new FlxSprite(0, 30).makeGraphic(16, 16, FlxColor.TRANSPARENT), 0, 0, 16);
		mustHitIndicator.scrollFactor.set(1, 0);
		mustHitIndicator.flipY = true;
		mustHitIndicator.offset.x += mustHitIndicator.width/2;
		add(mustHitIndicator);
		add(iconsGroup);

		rebuildGridElements();
		
		selectionBox = new FlxSprite().makeGraphic(1, 1, FlxColor.CYAN);
		selectionBox.alpha = 0.4;
		selectionBox.blend = ADD;
		selectionBox.scrollFactor.set();
		selectionBox.visible = false;
		add(selectionBox);

		infoBox = new PsychUIBox(infoBoxPosition.x, infoBoxPosition.y, 220, 220, ['Information']);
		infoBox.scrollFactor.set();
		infoBox.cameras = [camUI];
		infoText = new FlxText(15, 15, 230, '', 16);
		infoText.scrollFactor.set();
		infoBox.getTab('Information').menu.add(infoText);
		add(infoBox);

		mainBox = new PsychUIBox(mainBoxPosition.x, mainBoxPosition.y, 330, 305, ['Charting', 'Data', 'Events', 'Lines', 'Note', 'Section', 'Song']);
		mainBox.selectedName = 'Song';
		mainBox.scrollFactor.set();
		mainBox.cameras = [camUI];
		add(mainBox);

		autoSaveIcon = new FlxSprite(50).loadGraphic(Paths.image('editors/autosave'));
		autoSaveIcon.screenCenter(Y);
		autoSaveIcon.scale.set(0.6, 0.6);
		autoSaveIcon.antialiasing = ClientPrefs.data.antialiasing;
		autoSaveIcon.scrollFactor.set();
		autoSaveIcon.alpha = 0;
		add(autoSaveIcon);

		// save data positions for the UI boxes
		if(chartEditorSave.data.mainBoxPosition != null && chartEditorSave.data.mainBoxPosition.length > 1)
			mainBox.setPosition(chartEditorSave.data.mainBoxPosition[0], chartEditorSave.data.mainBoxPosition[1]);
		if(chartEditorSave.data.infoBoxPosition != null && chartEditorSave.data.infoBoxPosition.length > 1)
			infoBox.setPosition(chartEditorSave.data.infoBoxPosition[0], chartEditorSave.data.infoBoxPosition[1]);

		upperBox = new PsychUIBox(40, 40, 330, 300, ['File', 'Edit', 'View']);
		upperBox.scrollFactor.set();
		upperBox.isMinimized = true;
		upperBox.minimizeOnFocusLost = true;
		upperBox.canMove = false;
		upperBox.cameras = [camUI];
		upperBox.bg.visible = false;
		add(upperBox);

		outputTxt = new FlxText(25, FlxG.height - 50, FlxG.width - 50, '', 20);
		outputTxt.borderSize = 2;
		outputTxt.borderStyle = OUTLINE_FAST;
		outputTxt.scrollFactor.set();
		outputTxt.cameras = [camUI];
		outputTxt.alpha = 0;
		add(outputTxt);
		updateJsonData();
		
		// TABS
		////// for main box
		addChartingTab();
		addDataTab();
		addEventsTab();
		addLinesTab();
		addNoteTab();
		addSectionTab();
		addSongTab();
		
		////// for upper box
		addFileTab();
		addEditTab();
		addViewTab();
		//

		loadMusic();
		reloadNotesDropdowns();
		if(!_shouldReset)
		{
			vocals.time = opponentVocals.time = FlxG.sound.music.time = Conductor.songPosition - Conductor.offset;
			for (trk in allVoiceTracks)
    			if(trk != null && FlxG.sound.music.time >= trk.length) trk.pause();
			if(FlxG.sound.music.time >= opponentVocals.length)
				opponentVocals.pause();
		}

		reloadNotes();
		updateGridVisibility();

		// CHARACTERS FOR THE DROP DOWNS
		var gameOverCharacters:Array<String> = loadFileList('characters/', 'data/characterList.txt');
		var characterList:Array<String> = gameOverCharacters.filter((name:String) -> (!name.endsWith('-dead') && !name.endsWith('-death')));
		playerDropDown.list = characterList;
		opponentDropDown.list = characterList;
		girlfriendDropDown.list = characterList;
		lineCharDropDown.list = characterList;

		gameOverCharacters.insert(0, '');
		gameOverCharacters.sort(function(a:String, b:String)
		{
			if((a == '' || a.endsWith('-dead') || a.endsWith('-death')) && !(b == '' || b.endsWith('-dead') || b.endsWith('-death'))) return -1; //Prioritize "-dead" or "-death" characters
			return 0;
		});
		gameOverCharDropDown.list = gameOverCharacters;

		stageDropDown.list = loadFileList('stages/', 'data/stageList.txt');
		onChartLoaded();

		var tipText:FlxText = new FlxText(FlxG.width - 210, FlxG.height - 30, 200, 'Press F1 for Help', 20);
		tipText.cameras = [camUI];
		tipText.setFormat(null, 16, FlxColor.WHITE, RIGHT);
		tipText.borderColor = FlxColor.BLACK;
		tipText.scrollFactor.set();
		tipText.borderSize = 1;
		tipText.active = false;
		add(tipText);

		tipBg = new FlxSprite().makeGraphic(1, 1, FlxColor.BLACK);
		tipBg.cameras = [camUI];
		tipBg.scale.set(FlxG.width, FlxG.height);
		tipBg.updateHitbox();
		tipBg.scrollFactor.set();
		tipBg.visible = tipBg.active = false;
		tipBg.alpha = 0.6;
		add(tipBg);
		
		fullTipText = new FlxText(0, 0, FlxG.width - 200);
		fullTipText.setFormat(Paths.font('vcr.ttf'), 20, FlxColor.WHITE, CENTER);
		fullTipText.cameras = [camUI];
		fullTipText.scrollFactor.set();
		fullTipText.visible = fullTipText.active = false;
		fullTipText.text = [
			"W/S/Mouse Wheel - Move Conductor's Time",
			"A/D - Change Sections | Home/End - Start/End of Song",
			"Middle Drag / Ctrl + Wheel / Ctrl + Left,Right - Horizontal Scroll",
			"Z/X or Alt + Wheel - Zoom In/Out | Left/Right - Change Snap",
			"Click & Drag Down - Place Note + Sustain | Hold Q/E - Sustain Length",
			"Click Character Icon - Set Section Camera Target",
			"M - Toggle Must Hit | G - Toggle GF Section | H - Hide/Show UI",
			"V - Toggle Waveform | Shift + V - Cycle Waveform Track",
			"Hold Shift/Alt - 4x Faster/Slower Move",
			"",
			"F12 - Preview | Enter - Playtest | Space - Play/Pause",
			"Alt/Shift + Click - Select | Right Drag - Box Select | Ctrl + Click - Move",
			"R - Reset Section | Shift + R - Start of Song",
			#if FLX_PITCH
			"[ / ] - Playback Rate | Alt + [ / ] - Reset Playback Rate",
			#end
			"",
			"Ctrl+Z / Ctrl+Y (Ctrl+Shift+Z) - Undo / Redo",
			"Ctrl+X / C / V - Cut / Copy / Paste | Ctrl+Shift+V - Paste at Playhead",
			"Ctrl+A - Select Section | Ctrl+S - Quicksave | Ctrl+Shift+S - Save As",
			"Event Cell: Click - Edit | , / . - Switch Sub-Event | Shift + ,/. - Reorder",
			"Event Cell: Insert - Add | Ctrl+D - Duplicate | Ctrl+Alt+C/V - Copy/Paste Sub-Event",
		].join('\n');
		fullTipText.screenCenter();
		add(fullTipText);
		super.create();
	}

	var gridColors:Array<FlxColor>;
	var gridColorsOther:Array<FlxColor>;
	function changeTheme(changeTo:ChartingTheme, ?doSave:Bool = true)
	{
		var oldTheme:ChartingTheme = theme;
		theme = changeTo;
		chartEditorSave.data.theme = changeTo;
		if(doSave) chartEditorSave.flush();

		switch(theme)
		{
			case LIGHT:
				bg.color = 0xFFA0A0A0;
				gridColors = [0xFFDFDFDF, 0xFFBFBFBF];
				gridColorsOther = [0xFF5F5F5F, 0xFF4A4A4A];
			case DARK:
				bg.color = 0xFF222222;
				gridColors = [0xFF3F3F3F, 0xFF2F2F2F];
				gridColorsOther = [0xFF1F1F1F, 0xFF111111];
			case VSLICE:
				bg.color = 0xFF673AB7;
				gridColors = [0xFFD0D0D0, 0xFFAFAFAF];
				gridColorsOther = [0xFF595959, 0xFF464646];
			case CUSTOM:
				bg.color = CoolUtil.colorFromString(chartEditorSave.data.customBgColor);
				gridColors = [CoolUtil.colorFromString(chartEditorSave.data.customGridColors[0]), CoolUtil.colorFromString(chartEditorSave.data.customGridColors[1])];
				gridColorsOther = [CoolUtil.colorFromString(chartEditorSave.data.customNextGridColors[0]), CoolUtil.colorFromString(chartEditorSave.data.customNextGridColors[1])];
			default:
				bg.color = 0xFF303030;
				gridColors = [0xFFDFDFDF, 0xFFBFBFBF];
				gridColorsOther = [0xFF5F5F5F, 0xFF4A4A4A];
		}

		if(theme != oldTheme || theme == CUSTOM)
		{
			if(gridBg != null)
			{
				gridBg.loadGrid(gridColors[0], gridColors[1]);
				gridBg.vortexLineEnabled = vortexEnabled;
				gridBg.vortexLineSpace = GRID_SIZE * 4 * curZoom;
			}
			if(prevGridBg != null)
			{
				prevGridBg.loadGrid(gridColorsOther[0], gridColorsOther[1]);
				prevGridBg.vortexLineEnabled = vortexEnabled;
				prevGridBg.vortexLineSpace = GRID_SIZE * 4 * curZoom;
			}
			if(nextGridBg != null)
			{
				nextGridBg.loadGrid(gridColorsOther[0], gridColorsOther[1]);
				nextGridBg.vortexLineEnabled = vortexEnabled;
				nextGridBg.vortexLineSpace = GRID_SIZE * 4 * curZoom;
			}
		}
	}

	function openNewChart()
	{
		var song:SwagSong = {
			song: 'Test',
			notes: [],
			events: [],
			bpm: 150,
			needsVoices: true,
			speed: 1,
			offset: 0,

			player1: 'bf',
			player2: 'dad',
			gfVersion: 'gf',
			stage: 'stage',
			format: 'psych_v1',
			vsliceSustains: true,
			sustainMode: 2
		};
		Song.chartPath = null;
		loadChart(song);
	}

	function prepareReload()
	{
		var oldPlayers:Int = GRID_PLAYERS;
		syncGridPlayers();
		if(oldPlayers != GRID_PLAYERS)
			rebuildGridLayout();
		updateJsonData();
		loadMusic();
		reloadNotes();
		onChartLoaded();
		updateHeads(true);
		
		autoSaveTime = 0;
		Conductor.songPosition = 0;
		if(FlxG.sound.music != null) FlxG.sound.music.time = 0;
		curSec = 0;
		loadSection();
		forceDataUpdate = true;
	}

	function onChartLoaded()
	{
		if(PlayState.SONG == null) return;

		// SONG TAB
		songNameInputText.text = PlayState.SONG.song;
		allowVocalsCheckBox.checked = (PlayState.SONG.needsVoices != false); //If the song for some reason does not have this value, it will be set to true

		bpmStepper.value = PlayState.SONG.bpm;
		scrollSpeedStepper.value = PlayState.SONG.speed;
		audioOffsetStepper.value = Reflect.hasField(PlayState.SONG, 'offset') ? PlayState.SONG.offset : 0;
		Conductor.offset = audioOffsetStepper.value;

		playerDropDown.selectedLabel = PlayState.SONG.player1;
		opponentDropDown.selectedLabel = PlayState.SONG.player2;
		girlfriendDropDown.selectedLabel = PlayState.SONG.gfVersion;
		stageDropDown.selectedLabel = PlayState.SONG.stage;
		StageData.loadDirectory(PlayState.SONG);

		// DATA TAB
		gameOverCharDropDown.selectedLabel = PlayState.SONG.gameOverChar;
		gameOverSndInputText.text = PlayState.SONG.gameOverSound;
		gameOverLoopInputText.text = PlayState.SONG.gameOverLoop;
		gameOverRetryInputText.text = PlayState.SONG.gameOverEnd;

		noRGBCheckBox.checked = (PlayState.SONG.disableNoteRGB == true);
		var sustainModeLoaded:Null<Int> = PlayState.SONG.sustainMode;
		sustainModeDropDown.selectedIndex = sustainModeLoaded != null ? Std.int(FlxMath.bound(sustainModeLoaded, 0, 2)) : (PlayState.SONG.vsliceSustains == true ? 2 : 0);
		noteTextureInputText.text = PlayState.SONG.arrowSkin;
		noteSplashesInputText.text = PlayState.SONG.splashSkin;

		curLineSelected = 0;
		updateLineTabUI();
	}
	
	var noteSelectionSine:Float = 0;
	var selectedNotes:Array<MetaNote> = [];
	var ignoreClickForThisFrame:Bool = false;
	var outputAlpha:Float = 0;
	var songFinished:Bool = false;

	var fileDialog:FileDialogHandler = new FileDialogHandler();
	var lastFocus:PsychUIInputText;

	var autoSaveTime:Float = 0;
	var autoSaveCap:Int = 2; //in minutes
	var backupLimit:Int = 10;

	var lastBeatHit:Int = 0;
	override function update(elapsed:Float)
	{
		if(!fileDialog.completed)
		{
			lastFocus = PsychUIInputText.focusOn;
			return;
		}

		for (num => key in keysArray)
			_keysPressedBuffer[num] = FlxG.keys.checkStatus(key, JUST_PRESSED);

		if(autoSaveCap > 0)
		{
			autoSaveTime += elapsed / 60.0;
			//trace(autoSaveTime);
			//#if debug if(FlxG.keys.justPressed.J) autoSaveTime += 20/60.0; #end
			if(autoSaveTime >= autoSaveCap #if debug || FlxG.keys.justPressed.NUMPADMULTIPLY #end)
			{
				FlxTween.cancelTweensOf(autoSaveIcon);
				autoSaveTime = 0;
				autoSaveIcon.alpha = 0;
				updateChartData();
				var chartName:String = 'unknown';
				if(Song.chartPath != null)
				{
					chartName = Song.chartPath.replace('\\', '/');
					chartName = chartName.substring(chartName.lastIndexOf('/')+1, chartName.lastIndexOf('.'));
				}
				chartName += DateTools.format(Date.now(), '_%Y-%m-%d_%H-%M-%S');
				var songCopy:SwagSong = Reflect.copy(PlayState.SONG);
				Reflect.setField(songCopy, '__original_path', Song.chartPath);
				var dataToSave:String = haxe.Json.stringify(songCopy);
				//trace(chartName, dataToSave);
				if(!FileSystem.isDirectory('backups')) FileSystem.createDirectory('backups');
				File.saveContent('backups/$chartName.$BACKUP_EXT', dataToSave);

				if(backupLimit > 0)
				{
					var files:Array<String> = FileSystem.readDirectory('backups/').filter((file:String) -> file.endsWith('.$BACKUP_EXT'));
					if(files.length > backupLimit)
					{
						var incorrect:Array<String> = [];
						var map:Map<String, Float> = [];
						for(file in files)
						{
							var split:Array<String> = file.split('_');
							if(split.length > 2) //is properly formatted
							{
								try
								{
									var timeStr:String = split[split.length-1].replace('-', ':');
									timeStr = timeStr.substr(0, timeStr.indexOf('.'));

									var fileJoin:String = split[split.length-2] + ' ' + timeStr;
									var date:Date = Date.fromString(fileJoin);
									//trace(fileJoin, date.getTime());
									map.set(file, date.getTime());
								}
								catch(e:Exception)
								{
									incorrect.push(file);
								}
							}
							else incorrect.push(file);
						}

						if(incorrect.length > 0) files = files.filter((file:String) -> !incorrect.contains(file));
						files.sort(function(a:String, b:String) return map.get(a) > map.get(b) ? 1 : -1);

						while(files.length > backupLimit)
						{
							var file = files.shift();
							//trace('removed $file');
							try
							{
								FileSystem.deleteFile('backups/$file');
							}
							catch(e:Exception) {}
						}
					}
				}

				FlxTween.tween(autoSaveIcon, {alpha: 1}, 0.5, {onComplete: function(_)
					FlxTween.tween(autoSaveIcon, {alpha: 0}, 0.5, {startDelay: 2})
				});
			}
		}

		ClientPrefs.toggleVolumeKeys(PsychUIInputText.focusOn == null);

		var lastTime:Float = Conductor.songPosition;
		outputAlpha = Math.max(0, outputAlpha - elapsed);
		var holdingAlt:Bool = FlxG.keys.pressed.ALT;
		if(FlxG.sound.music != null)
		{
			if(PsychUIInputText.focusOn == null) //If not typing anything
			{
				if(FlxG.keys.justPressed.F12)
				{
					super.update(elapsed);
					openEditorPlayState();
					lastFocus = PsychUIInputText.focusOn;
					return;
				}
				else if(FlxG.keys.justPressed.F1)
				{
					var vis:Bool = !fullTipText.visible;
					tipBg.visible = tipBg.active = fullTipText.visible = fullTipText.active = vis;
				}

				var goingBack:Bool = false;
				if(FlxG.keys.pressed.RBRACKET || (FlxG.keys.pressed.LBRACKET && (goingBack = true)))
				{
					if(holdingAlt)
					{
						if(playbackRate != 1)
						{
							playbackRate = 1;
							setPitch();
						}
					}
					else
					{
						playbackRate = FlxMath.bound(playbackRate + elapsed * (!goingBack ? 1 : -1), playbackSlider.min, playbackSlider.max);
						setPitch();
					}
					playbackSlider.value = playbackRate;
				}

				if(vortexEnabled && _keysPressedBuffer.contains(true))
				{
					var typeSelected:String = noteTypes[noteTypeDropDown.selectedIndex];
					if(typeSelected != null)
					{
						typeSelected = typeSelected.trim();
						if(typeSelected.length < 1) typeSelected = null;
					}

					var sectionStart:Float = cachedSectionTimes[curSec];
					var strumTime:Float = Conductor.songPosition - sectionStart;
					strumTime -= strumTime % (Conductor.stepCrochet * 16 / curQuant);
					strumTime += sectionStart;

					trace('Vortex editor press at time: $strumTime');
					var deletedNotes:Array<MetaNote> = [];
					var addedNotes:Array<MetaNote> = [];
					for (num => press in _keysPressedBuffer)
					{
						if(!press) continue;

						// Try to find a note to delete first
						var didDelete:Bool = false;
						for (note in curRenderedNotes)
						{
							if(note == null || note.isEvent) continue;

							if(note.songData[1] == num && Math.abs(strumTime - note.strumTime) < 1)
							{
								deletedNotes.push(note);
								didDelete = true;
								break;
							}
						}

						if(didDelete) continue;

						// If no notes were found, add a new in its place
						var didAdd:Bool = false;
						var noteSetupData:Array<Dynamic> = [strumTime, num, 0];
						if(typeSelected != null) noteSetupData.push(typeSelected);
	
						var noteAdded:MetaNote = createNote(noteSetupData);
						for (num in sectionFirstNoteID...notes.length)
						{
							var note = notes[num];
							if(note.strumTime >= strumTime)
							{
								notes.insert(num, noteAdded);
								didAdd = true;
								break;
							}
						}
						if(!didAdd) notes.push(noteAdded);
						addedNotes.push(noteAdded);
					}

					if(deletedNotes.length > 0)
					{
						var wasSelected:Bool = false;
						for (note in deletedNotes)
						{
							if(selectedNotes.contains(note))
							{
								selectedNotes.remove(note);
								wasSelected = true;
							}
							notes.remove(note);
						}
						if(wasSelected) onSelectNote();
						addUndoAction(DELETE_NOTE, {notes: deletedNotes});
					}
					if(addedNotes.length > 0)
						addUndoAction(ADD_NOTE, {notes: addedNotes});

					softReloadNotes(true);
				}
				else if(FlxG.keys.justPressed.A != FlxG.keys.justPressed.D && !holdingAlt)
				{
					if(FlxG.sound.music.playing)
						setSongPlaying(false);

					var shiftAdd:Int = FlxG.keys.pressed.SHIFT ? 4 : 1;

					if(FlxG.keys.justPressed.A)
					{
						if(curSec - shiftAdd < 0) shiftAdd = curSec;

						if(shiftAdd > 0)
						{
							loadSection(curSec - shiftAdd);
							Conductor.songPosition = FlxG.sound.music.time = cachedSectionTimes[curSec] - Conductor.offset + 0.000001;
						}
					}
					else if(FlxG.keys.justPressed.D)
					{
						if(curSec + shiftAdd >= PlayState.SONG.notes.length) shiftAdd = PlayState.SONG.notes.length - curSec - 1;
						
						if(shiftAdd > 0)
						{
							loadSection(curSec + shiftAdd);
							Conductor.songPosition = FlxG.sound.music.time = cachedSectionTimes[curSec] - Conductor.offset + 0.000001;
						}
					}
				}
				else if(FlxG.keys.justPressed.HOME)
				{
					setSongPlaying(false);
					Conductor.songPosition = FlxG.sound.music.time = 0;
					loadSection(0);
				}
				else if(FlxG.keys.justPressed.END)
				{
					setSongPlaying(false);
					Conductor.songPosition = FlxG.sound.music.time = FlxG.sound.music.length - 1;
					loadSection(PlayState.SONG.notes.length - 1);
				}
				else if(FlxG.keys.justPressed.R)
				{
					var timeToGoBack:Float = 0;
					if(!FlxG.keys.pressed.SHIFT) timeToGoBack = cachedSectionTimes[curSec] + (curSec > 0 ? 0.000001 : 0);
					else loadSection(0);
					Conductor.songPosition = FlxG.sound.music.time = vocals.time = opponentVocals.time = timeToGoBack;
					for (trk in allVoiceTracks) if(trk != null) trk.time = timeToGoBack;
				}
				else if(FlxG.keys.pressed.CONTROL && FlxG.mouse.wheel != 0)
				{
					scrollX = clampScrollX(scrollX - FlxG.mouse.wheel * GRID_SIZE * 2);
				}
				else if(holdingAlt && FlxG.mouse.wheel != 0)
				{
					changeGridZoom(FlxG.mouse.wheel > 0 ? 1 : -1);
				}
				else if(FlxG.keys.pressed.W != FlxG.keys.pressed.S || FlxG.mouse.wheel != 0)
				{
					if(FlxG.sound.music.playing)
						setSongPlaying(false);

					if(mouseSnapCheckBox.checked && FlxG.mouse.wheel != 0)
					{
						var snap:Float = Conductor.stepCrochet / (curQuant/16) / curZoom;
						var timeAdd:Float = (FlxG.keys.pressed.SHIFT ? 4 : 1) / (holdingAlt ? 4 : 1) * -FlxG.mouse.wheel * snap;
						var time:Float = Math.round((FlxG.sound.music.time + timeAdd) / snap) * snap;
						if(time > 0) time += 0.000001; //goes at the start of a section more properly
						FlxG.sound.music.time = time;
					}
					else
					{
						var speedMult:Float = (FlxG.keys.pressed.SHIFT ? 4 : 1) * (FlxG.mouse.wheel != 0 ? 4 : 1) / (holdingAlt ? 4 : 1);
						if(FlxG.keys.pressed.W || FlxG.mouse.wheel > 0)
							FlxG.sound.music.time -= Conductor.crochet * speedMult * 1.5 * elapsed / curZoom;
						else if(FlxG.keys.pressed.S || FlxG.mouse.wheel < 0)
							FlxG.sound.music.time += Conductor.crochet * speedMult * 1.5 * elapsed / curZoom;
					}

					FlxG.sound.music.time = FlxMath.bound(FlxG.sound.music.time, 0, FlxG.sound.music.length - 1);
					if(FlxG.sound.music.playing) setSongPlaying(!FlxG.sound.music.playing);
				}
				else if(FlxG.keys.justPressed.SPACE)
				{
					setSongPlaying(!FlxG.sound.music.playing);
				}
			}

			if(!songFinished) Conductor.songPosition = FlxMath.bound(FlxG.sound.music.time + Conductor.offset, 0, FlxG.sound.music.length - 1);
			updateScrollY();
		}

		super.update(elapsed);
		
		if(songFinished)
		{
			onSongComplete();
			lastTime = FlxG.sound.music.time;
			songFinished = false;
		}
		else if(FlxG.sound.music != null)
		{
			for (trk in allVoiceTracks)
    			if(trk != null && FlxG.sound.music.time >= trk.length) trk.pause();
			if(FlxG.sound.music.time >= opponentVocals.length)
				opponentVocals.pause();

			while(curSec > 0 && Conductor.songPosition < cachedSectionTimes[curSec])
				loadSection(curSec - 1);
			while(curSec < cachedSectionTimes.length - 1 && Conductor.songPosition >= cachedSectionTimes[curSec + 1])
				loadSection(curSec + 1);
		}

		if(PsychUIInputText.focusOn == null && lastFocus == null)
		{
			var doCut:Bool = false;
			var canContinue:Bool = true;
			if(FlxG.keys.justPressed.ENTER)
			{
				goToPlayState();
				return;
			}
			else if(FlxG.keys.pressed.CONTROL && !isMovingNotes && (FlxG.keys.justPressed.Z || FlxG.keys.justPressed.Y || FlxG.keys.justPressed.X ||
				FlxG.keys.justPressed.C || FlxG.keys.justPressed.V || FlxG.keys.justPressed.A || FlxG.keys.justPressed.S || FlxG.keys.justPressed.D || FlxG.keys.justPressed.LEFT || FlxG.keys.justPressed.RIGHT))
			{
				canContinue = false;
				if(FlxG.keys.justPressed.Z)
				{
					if(FlxG.keys.pressed.SHIFT) redo();
					else undo();
				}
				else if(FlxG.keys.justPressed.Y)
					redo();
				else if(FlxG.keys.justPressed.D)
				{
					if(selectedNotes.length == 1 && selectedNotes[0].isEvent)
						duplicateSelectedSubEvent();
				}
				else if((doCut = FlxG.keys.justPressed.X) || FlxG.keys.justPressed.C)
				{
					if(!doCut && holdingAlt && selectedNotes.length == 1 && selectedNotes[0].isEvent)
					{
						copySelectedSubEvent(false);
					}
					else if(selectedNotes.length > 0)
					{
						copiedNotes = [];
						copiedEvents = [];
						var pushedNotes:Array<Array<Dynamic>> = [];

						for (note in selectedNotes)
						{
							if(note == null) continue;

							var copied:Array<Dynamic> = makeNoteDataCopy(note.songData, note.isEvent);
							pushedNotes.push(copied);
							if(note.isEvent) copiedEvents.push(copied);
							else copiedNotes.push(copied);
						}
						pushedNotes.sort((a:Array<Dynamic>, b:Array<Dynamic>) -> FlxSort.byValues(FlxSort.ASCENDING, a[0], b[0]));

						var minTime:Float = pushedNotes[0][0];
						for (note in pushedNotes)
							note[0] -= minTime;
					}
				}
				else if(FlxG.keys.justPressed.V)
				{
					if(holdingAlt)
					{
						pasteSubEvents();
					}
					else if(FlxG.keys.pressed.SHIFT)
					{
						pasteAtPlayhead();
					}
					else if(copiedNotes.length > 0 || copiedEvents.length > 0)
					{
						selectionBox.visible = false;
						stopMovingNotes();
						resetSelectedNotes();
						selectedNotes = pasteCopiedNotesToSection();
						selectedNotes.sort(PlayState.sortByTime);

						var didFind:Bool = false;
						var minNoteData:Float = Math.POSITIVE_INFINITY;
						for (note in selectedNotes)
						{
							if(note == null || note.isEvent) continue;

							if(minNoteData > note.songData[1]) minNoteData = note.songData[1];
							didFind = true;
						}
						if(!didFind) minNoteData = 0;

						var pushedNotes:Array<MetaNote> = [];
						var pushedEvents:Array<EventMetaNote> = [];
						for (note in selectedNotes)
						{
							if(note == null) continue;

							if(!note.isEvent)
							{
								note.changeNoteData(Std.int(note.songData[1] - minNoteData));
								pushedNotes.push(note);
							}
							else pushedEvents.push(cast (note, EventMetaNote));
						}
						addUndoAction(ADD_NOTE, {notes: pushedNotes, events: pushedEvents});
						moveSelectedNotes(Std.int(minNoteData), selectedNotes[0].y);
					}
				}
				else if(FlxG.keys.justPressed.A)
				{
					var sel = selectedNotes;
					selectedNotes = curRenderedNotes.members.copy();
					addUndoAction(SELECT_NOTE, {old: sel, current: selectedNotes.copy()});
					onSelectNote();
				}
				else if(FlxG.keys.justPressed.S)
					saveChart(!FlxG.keys.pressed.SHIFT);
				else if(FlxG.keys.justPressed.LEFT)
					scrollX = clampScrollX(scrollX - GRID_SIZE * GRID_COLUMNS_PER_PLAYER);
				else if(FlxG.keys.justPressed.RIGHT)
					scrollX = clampScrollX(scrollX + GRID_SIZE * GRID_COLUMNS_PER_PLAYER);
			}
			
			if(doCut || FlxG.keys.justPressed.DELETE || FlxG.keys.justPressed.BACKSPACE || (isMovingNotes && (FlxG.mouse.justPressedRight || FlxG.keys.justPressed.ESCAPE))) // Delete button
			{
				if(selectedNotes.length > 0)
				{
					var removedNotes:Array<MetaNote> = [];
					var removedEvents:Array<EventMetaNote> = [];
					while(selectedNotes.length > 0)
					{
						var note:MetaNote = selectedNotes[0];
						selectedNotes.shift();
						if(note == null) continue;
		
						var kind:String = !note.isEvent ? 'note' : 'event';
						trace('Removed $kind at time: ${note.strumTime}');
						if(!note.isEvent)
						{
							notes.remove(note);
							removedNotes.push(note);
						}
						else
						{
							var ev:EventMetaNote = cast (note, EventMetaNote);
							events.remove(ev);
							removedEvents.push(ev);
						}
					}
					movingNotes.clear();
					isMovingNotes = false;
					selectedNotes = [];
					onSelectNote();
					softReloadNotes();
					addUndoAction(DELETE_NOTE, {notes: removedNotes, events: removedEvents});
				}
			}
			else if(canContinue)
			{
				if(FlxG.keys.justPressed.LEFT != FlxG.keys.justPressed.RIGHT)
				{
					if(FlxG.keys.justPressed.LEFT)
						curQuant = quantizations[Std.int(Math.max(quantizations.indexOf(curQuant) - 1, 0))];
					else
						curQuant = quantizations[Std.int(Math.min(quantizations.indexOf(curQuant) + 1, quantizations.length - 1))];
					forceDataUpdate = true;
				}
				else if(FlxG.keys.justPressed.Z != FlxG.keys.justPressed.X)
				{
					changeGridZoom(FlxG.keys.justPressed.Z ? -1 : 1);
				}
				else if(FlxG.keys.justPressed.M)
				{
					var sec = getCurChartSection();
					if(sec != null)
					{
						Reflect.deleteField(sec, 'cameraTarget');
						sec.mustHitSection = !sec.mustHitSection;
						mustHitCheckBox.checked = sec.mustHitSection;
						updateCamTargetList();
						updateHeads(true);
						showOutput('Must Hit: ' + (sec.mustHitSection ? 'Player' : 'Opponent'));
					}
				}
				else if(FlxG.keys.justPressed.G)
				{
					var sec = getCurChartSection();
					if(sec != null)
					{
						sec.gfSection = !sec.gfSection;
						gfSectionCheckBox.checked = sec.gfSection;
						updateHeads(true);
						showOutput('GF Section: ' + (sec.gfSection ? 'ON' : 'OFF'));
					}
				}
				else if(FlxG.keys.justPressed.H)
				{
					toggleUI();
				}
				else if(FlxG.keys.justPressed.V)
				{
					if(FlxG.keys.pressed.SHIFT)
						cycleWaveformTarget();
					else
					{
						chartEditorSave.data.waveformEnabled = waveformEnabled = !waveformEnabled;
						updateWaveform();
						showOutput('Waveform: ' + (waveformEnabled ? 'ON' : 'OFF'));
					}
				}
				else if(FlxG.keys.justPressed.COMMA || FlxG.keys.justPressed.PERIOD)
				{
					if(selectedNotes.length == 1 && selectedNotes[0].isEvent)
					{
						var dir:Int = FlxG.keys.justPressed.COMMA ? -1 : 1;
						if(FlxG.keys.pressed.SHIFT)
							moveSelectedSubEvent(dir);
						else
						{
							var ev:EventMetaNote = cast (selectedNotes[0], EventMetaNote);
							if(ev.events.length > 1)
							{
								curEventSelected = FlxMath.wrap(curEventSelected + dir, 0, ev.events.length - 1);
								updateSelectedEventText();
							}
						}
					}
				}
				else if(FlxG.keys.justPressed.INSERT)
				{
					if(selectedNotes.length == 1 && selectedNotes[0].isEvent)
						addSubEventToSelected();
				}
			}
		}

		if(selectionBox.visible)
		{
			if(FlxG.mouse.releasedRight)
			{
				var sel = selectedNotes.copy();
				updateSelectionBox();
				if(!FlxG.keys.pressed.SHIFT && !holdingAlt)
					resetSelectedNotes();

				var selectionBounds = selectionBox.getScreenBounds(null, camUI);
				for (note in curRenderedNotes)
				{
					if(note == null) continue;

					if(!selectedNotes.contains(note) || holdingAlt /*&& FlxG.overlap(selectionBox, note)*/) //overlap doesnt work here
					{
						var noteBounds = note.getScreenBounds(null, camUI);
						noteBounds.left -= scrollX;
						noteBounds.right -= scrollX;
						noteBounds.top -= scrollY;
						noteBounds.bottom -= scrollY;

						if(selectionBounds.overlaps(noteBounds))
						{
							if(holdingAlt && selectedNotes.contains(note))
							{
								selectedNotes.remove(note);
								note.colorTransform.redMultiplier = note.colorTransform.greenMultiplier = note.colorTransform.blueMultiplier = 1;
								if(note.animation.curAnim != null) note.animation.curAnim.curFrame = 0;
							}
							else selectedNotes.push(note);
							onSelectNote();
						}
					}
				}
				selectionBox.visible = false;
				addUndoAction(SELECT_NOTE, {old: sel, current: selectedNotes.copy()});
			}
			else if(FlxG.mouse.justMoved)
				updateSelectionBox();
		}
		else if(FlxG.mouse.pressedRight && (FlxG.mouse.deltaScreenX != 0 || FlxG.mouse.deltaScreenY != 0))
		{
			selectionBox.setPosition(FlxG.mouse.screenX, FlxG.mouse.screenY);
			selectionStart.set(FlxG.mouse.screenX, FlxG.mouse.screenY);
			selectionBox.visible = true;
			updateSelectionBox();
		}
		
		if(!uiHidden && FlxG.mouse.justPressed && (FlxG.mouse.overlaps(mainBox.bg) || FlxG.mouse.overlaps(infoBox.bg)))
			ignoreClickForThisFrame = true;

		if(!ignoreClickForThisFrame && FlxG.mouse.justPressed && !isMovingNotes)
		{
			for (i => icon in icons)
			{
				if(icon != null && FlxG.mouse.x >= icon.x && FlxG.mouse.x <= icon.x + icon.width
					&& FlxG.mouse.screenY >= icon.y && FlxG.mouse.screenY <= icon.y + icon.height)
				{
					var lineID:Int = gridToLineID(i);
					var sec = getCurChartSection();
					if(sec != null)
					{
						if(GRID_PLAYERS <= 2)
						{
							Reflect.deleteField(sec, 'cameraTarget');
							sec.mustHitSection = (lineID == 1);
							mustHitCheckBox.checked = sec.mustHitSection;
						}
						else
						{
							sec.cameraTarget = lineID;
							if(lineID == 0 || lineID == 1)
							{
								sec.mustHitSection = (lineID == 1);
								mustHitCheckBox.checked = sec.mustHitSection;
							}
						}
						updateCamTargetList();
						updateHeads(true);
						showOutput('Cam Target: Line ${lineID + 1}');
						ignoreClickForThisFrame = true;
					}
					break;
				}
			}
		}

		var minX:Float = gridBg.x;
		if(SHOW_EVENT_COLUMN && lockedEvents) minX += GRID_SIZE;

		if(draggingSustainNote != null)
		{
			if(FlxG.mouse.pressed && draggingSustainNote.exists)
			{
				var dragY:Float = FlxG.mouse.y - gridBg.y;
				if(!FlxG.keys.pressed.SHIFT)
					dragY -= dragY % (GRID_SIZE / (curQuant / 16));
				var targetTime:Float = (dragY / GRID_SIZE * Conductor.stepCrochet / curZoom) + cachedSectionTimes[curSec];
				var rawLen:Float = Math.max(0, targetTime - draggingSustainNote.strumTime);
				var stepC:Float = cachedSectionCrochets[curSec] / 4;
				var prevLen:Float = draggingSustainNote.sustainLength;
				draggingSustainNote.setSustainLength(rawLen, stepC, curZoom);
				if(draggingSustainNote.sustainLength != prevLen && selectedNotes.length == 1 && selectedNotes[0] == draggingSustainNote)
					susLengthLastVal = susLengthStepper.value = draggingSustainNote.sustainLength;
			}
			else
				draggingSustainNote = null;
		}

		if(isMovingNotes && FlxG.mouse.justReleased)
			stopMovingNotes();

		if(FlxG.mouse.x >= minX && FlxG.mouse.x < gridBg.x + gridBg.width)
		{
			var diffX:Float = FlxG.mouse.x - gridBg.x;
			var diffY:Float = FlxG.mouse.y - gridBg.y;
			if(!FlxG.keys.pressed.SHIFT)
				diffY -= diffY % (GRID_SIZE / (curQuant/16));

			if(nextGridBg.visible) diffY = Math.min(diffY, gridBg.height + nextGridBg.height);
			else diffY = Math.min(diffY, gridBg.height);

			if(prevGridBg.visible) diffY = Math.max(diffY, -prevGridBg.height);
			else diffY = Math.max(diffY, 0);

			var noteData:Int = Math.floor(diffX / GRID_SIZE);
			dummyArrow.visible = !selectionBox.visible;
			dummyArrow.x = gridBg.x + noteData * GRID_SIZE;
			if(SHOW_EVENT_COLUMN)
				noteData--;

			if(FlxG.keys.pressed.SHIFT || FlxG.mouse.y >= gridBg.y || !prevGridBg.visible)
				dummyArrow.y = gridBg.y + diffY;
			else
			{
				var t:Float = (diffY - (GRID_SIZE / (curQuant/16)));
				if(FlxG.mouse.y >= gridBg.y) t *= curZoom;
				dummyArrow.y = gridBg.y + t;
			}

			if(isMovingNotes)
			{
				// Move note data
				var nData:Int = Std.int(Math.max(0, noteData));
				if(movingNotesLastData != nData)
				{
					var isFirst:Bool = true;
					var movingNotesMinData:Int = 0;
					var movingNotesMaxData:Int = 0;
					for (note in selectedNotes) //Find boundaries first
					{
						if(note == null || note.isEvent) continue;
	
						var data:Int = note.songData[1];
						if(isFirst || data < movingNotesMinData) movingNotesMinData = data;
						if(data > movingNotesMaxData) movingNotesMaxData = data;
						isFirst = false;
					}

					var diff:Int = nData - movingNotesLastData;
					var maxn:Int = (GRID_PLAYERS * GRID_COLUMNS_PER_PLAYER) - 1;
					movingNotesMinData += diff;
					movingNotesMaxData += diff;
					if(movingNotesMinData < 0)
						diff -= movingNotesMinData;
					else if(movingNotesMaxData > maxn)
						diff -= movingNotesMaxData - maxn;

					for (note in movingNotes)
					{
						if(note == null || note.isEvent) continue; //Events shouldn't change note data as they don't have one

						note.changeNoteData(note.songData[1] + diff);
						positionNoteXByData(note);
					}
				}
				movingNotesLastData = nData;

				// Move note strum time
				if(dummyArrow.y != movingNotesLastY)
				{
					var diff:Float = dummyArrow.y - movingNotesLastY;
					var curSecRow:Int = 0;
					for (note in movingNotes) //Try to figure out new strum time for the notes, DEFINITELY INACCURATE WITH BPM CHANGING, ALTHOUGH UNTESTED
					{
						if(note == null) continue;

						note.chartY += diff;
						var row:Float = (note.chartY / GRID_SIZE) * curZoom;
						while(curSecRow + 1 < cachedSectionRow.length && cachedSectionRow[curSecRow] <= row)
						{
							curSecRow++;
						}

						note.setStrumTime(Math.max(-5000, note.strumTime + (diff * cachedSectionCrochets[curSecRow] / 4) / GRID_SIZE * curZoom));
						positionNoteYOnTime(note, curSecRow);
						if(note.isEvent) cast (note, EventMetaNote).updateEventText();
					}
					movingNotesLastY = dummyArrow.y;
				}
			}
			else if(FlxG.mouse.justPressed && !ignoreClickForThisFrame)
			{
				if(FlxG.keys.pressed.CONTROL && FlxG.mouse.justPressed)
				{
					if(selectedNotes.length > 0)
						moveSelectedNotes(noteData, dummyArrow.y);
					else
						showOutput('You must select notes to move them!', true);
				}
				else if(FlxG.mouse.x >= gridBg.x && FlxG.mouse.x < gridBg.x + gridBg.width)
				{
					var closeNotes:Array<MetaNote> = curRenderedNotes.members.filter(function(note:MetaNote)
					{
						var chartY:Float = FlxG.mouse.y - note.chartY;
						return ((note.isEvent && noteData < 0) || (!note.isEvent && note.songData[1] == noteData)) && chartY >= 0 && chartY < GRID_SIZE;
					});
					closeNotes.sort(function(a:MetaNote, b:MetaNote) return Math.abs(a.chartY - FlxG.mouse.y) < Math.abs(b.chartY - FlxG.mouse.y) ? -1 : 1);

					var closest = closeNotes[0];
					if(closest != null && (!closest.isEvent || !lockedEvents))
					{
						if(FlxG.keys.pressed.SHIFT || holdingAlt) // Select Note/Event
						{
							var sel = selectedNotes.copy();
							if(!selectedNotes.contains(closest))
							{
								selectedNotes.push(closest);
								addUndoAction(SELECT_NOTE, {old: sel, current: selectedNotes.copy()});
							}
							else if(!holdingAlt)
							{
								resetSelectedNotes();
								selectedNotes.remove(closest);
								addUndoAction(SELECT_NOTE, {old: sel, current: selectedNotes.copy()});
							}
							trace('Notes selected: ' + selectedNotes.length);
						}
						else if(!FlxG.keys.pressed.CONTROL)
						{
							if(closest.isEvent)
							{
								if(selectedNotes.length == 1 && selectedNotes[0] == closest)
								{
									var ev:EventMetaNote = cast (closest, EventMetaNote);
									events.remove(ev);
									selectedNotes.remove(closest);
									curRenderedNotes.remove(closest, true);
									addUndoAction(DELETE_NOTE, {events: [ev]});
									onSelectNote();
								}
								else
								{
									var sel = selectedNotes.copy();
									resetSelectedNotes();
									selectedNotes.push(closest);
									curEventSelected = 0;
									addUndoAction(SELECT_NOTE, {old: sel, current: selectedNotes.copy()});
									if(!uiHidden) mainBox.selectedName = 'Events';
								}
							}
							else
							{
								notes.remove(closest);
								selectedNotes.remove(closest);
								curRenderedNotes.remove(closest, true);
								addUndoAction(DELETE_NOTE, {notes: [closest]});
							}
						}
						if(selectedNotes.length == 1) onSelectNote();
						forceDataUpdate = true;
					}
					else if(!holdingAlt && FlxG.mouse.y >= gridBg.y && FlxG.mouse.y < gridBg.y + gridBg.height) // Add note
					{
						var strumTime:Float = (diffY / GRID_SIZE * Conductor.stepCrochet / curZoom) + cachedSectionTimes[curSec];
						if(noteData >= 0)
						{
							trace('Added note at time: $strumTime');
							var didAdd:Bool = false;

							var noteSetupData:Array<Dynamic> = [strumTime, noteData, 0];
							var typeSelected:String = noteTypes[noteTypeDropDown.selectedIndex].trim();
							if(typeSelected != null && typeSelected.length > 0)
								noteSetupData.push(typeSelected);

							var noteAdded:MetaNote = createNote(noteSetupData);
							for (num in sectionFirstNoteID...notes.length)
							{
								var note = notes[num];
								if(note.strumTime >= strumTime)
								{
									notes.insert(num, noteAdded);
									didAdd = true;
									break;
								}
							}
							if(!didAdd) notes.push(noteAdded);

							if(!holdingAlt)
								resetSelectedNotes();

							selectedNotes.push(noteAdded);
							addUndoAction(ADD_NOTE, {notes: [noteAdded]});
							draggingSustainNote = noteAdded;
						}
						else if(!lockedEvents)
						{
							trace('Added event at time: $strumTime');
							var didAdd:Bool = false;

							var eventAdded:EventMetaNote = createEvent([strumTime, [[eventsList[Std.int(Math.max(eventDropDown.selectedIndex, 0))][0], value1InputText.text, value2InputText.text]]]);
							for (num in sectionFirstEventID...events.length)
							{
								var event = events[num];
								if(event.strumTime >= strumTime)
								{
									events.insert(num, eventAdded);
									didAdd = true;
									break;
								}
							}
							if(!didAdd) events.push(eventAdded);

							if(!holdingAlt)
								resetSelectedNotes();

							selectedNotes.push(eventAdded);
							addUndoAction(ADD_NOTE, {events: [eventAdded]});
							curEventSelected = 0;
							if(!uiHidden) mainBox.selectedName = 'Events';
						}
						onSelectNote();
						softReloadNotes();
					}
				}
			}
		}
		else if(!ignoreClickForThisFrame)
		{
			if(FlxG.mouse.justPressed)
				resetSelectedNotes();

			dummyArrow.visible = false;
		}
		ignoreClickForThisFrame = false;

		if(Conductor.songPosition != lastTime || forceDataUpdate)
		{
			var curTime:String = FlxStringUtil.formatTime(Conductor.songPosition / 1000, true);
			var songLength:String = (FlxG.sound.music != null) ? FlxStringUtil.formatTime(FlxG.sound.music.length / 1000, true) : '???';
			var str:String =  '$curTime / $songLength' +
							  '\n\nSection: $curSec | Beat: $curBeat' +
							  '\nStep: $curStep | BPM: ${cachedSectionBPMs[curSec]}' +
							  '\n\nSnap: ${curQuant}/16 | Zoom: ${Math.round(curZoom * 100)}%' +
							  '\nRate: ${FlxMath.roundDecimal(playbackRate, 2)}x | Sel: ${selectedNotes.length}';

			if(str != infoText.text)
			{
				infoText.text = str;
				if(infoText.autoSize) infoText.autoSize = false;
			}

			var vortexPlaying:Bool = (vortexEnabled && FlxG.sound.music != null && FlxG.sound.music.playing);
			var canPlayHitSound:Bool = (FlxG.sound.music != null && FlxG.sound.music.playing && lastTime < Conductor.songPosition);
			var hitSoundPlayer:Bool = (hitsoundPlayerStepper.value > 0);
			var hitSoundOpp:Bool = (hitsoundOpponentStepper.value > 0);
			for (note in curRenderedNotes)
			{
				if(note == null || note.isEvent) continue;

				note.alpha = (note.strumTime >= Conductor.songPosition) ? 1 : 0.6;
				if(Conductor.songPosition > note.strumTime && lastTime <= note.strumTime)
				{
					if(canPlayHitSound)
					{
						if(hitSoundPlayer && note.mustPress)
						{
							FlxG.sound.play(Paths.sound('hitsound'), hitsoundPlayerStepper.value);
							hitSoundPlayer = false;
						}
						else if(hitSoundOpp && !note.mustPress)
						{
							FlxG.sound.play(Paths.sound('hitsound'), hitsoundOpponentStepper.value);
							hitSoundOpp = false;
						}
					}

					if(vortexPlaying)
					{
						var strumNote:StrumNote = strumLineNotes.members[note.songData[1]];
						if(strumNote != null)
						{
							strumNote.playAnim('confirm', true);
							strumNote.resetAnim = Math.max(Conductor.stepCrochet * 1.25, note.sustainLength) / 1000 / playbackRate;
						}
					}
				}
			}
			forceDataUpdate = false;
			
			// moved from beatHit()
			if(metronomeStepper.value > 0 && lastBeatHit != curBeat)
				FlxG.sound.play(Paths.sound('Metronome_Tick'), metronomeStepper.value);

			lastBeatHit = curBeat;
		}

		if(selectedNotes.length > 0)
		{
			noteSelectionSine += elapsed;
			var sineValue:Float = 0.75 + Math.cos(Math.PI * noteSelectionSine * (isMovingNotes ? 8 : 2)) / 4;

			var qStep:Bool = FlxG.keys.justPressed.Q;
			var eStep:Bool = FlxG.keys.justPressed.E;
			if(FlxG.keys.pressed.Q && !FlxG.keys.pressed.E)
			{
				_qHoldTime += elapsed;
				if(_qHoldTime > 0.35)
				{
					_qHoldElapsed += elapsed;
					if(_qHoldElapsed >= 0.05)
					{
						_qHoldElapsed -= 0.05;
						qStep = true;
					}
				}
			}
			else { _qHoldTime = 0; _qHoldElapsed = 0; }

			if(FlxG.keys.pressed.E && !FlxG.keys.pressed.Q)
			{
				_eHoldTime += elapsed;
				if(_eHoldTime > 0.35)
				{
					_eHoldElapsed += elapsed;
					if(_eHoldElapsed >= 0.05)
					{
						_eHoldElapsed -= 0.05;
						eStep = true;
					}
				}
			}
			else { _eHoldTime = 0; _eHoldElapsed = 0; }

			var addSus:Float = (FlxG.keys.pressed.SHIFT ? 4 : 1) * (Conductor.stepCrochet / 2);
			if(qStep) addSus *= -1;

			if(qStep != eStep && selectedNotes.length != 1)
				susLengthStepper.value += addSus;

			for (note in selectedNotes)
			{
				if(note == null || !note.exists) continue;

				if(!note.isEvent)
				{
					if(qStep != eStep)
					{
						var nSec:Int = findSectionAtTime(note.strumTime);
						note.setSustainLength(note.sustainLength + addSus, cachedSectionCrochets[nSec] / 4, curZoom);
						if(selectedNotes.length == 1)
							susLengthLastVal = susLengthStepper.value = note.sustainLength;
					}
					note.animation.update(elapsed);
				}
				note.colorTransform.redMultiplier = note.colorTransform.greenMultiplier = note.colorTransform.blueMultiplier = sineValue;
			}
		}
		else
		{
			noteSelectionSine = 0;
			_qHoldTime = _qHoldElapsed = _eHoldTime = _eHoldElapsed = 0;
		}

		outputTxt.alpha = outputAlpha;
		outputTxt.visible = (outputAlpha > 0);
		if(FlxG.mouse.pressedMiddle)
			scrollX = clampScrollX(scrollX - FlxG.mouse.deltaScreenX);

		FlxG.camera.scroll.x = scrollX;
		FlxG.camera.scroll.y = scrollY;
		lastFocus = PsychUIInputText.focusOn;
	}

	function moveSelectedNotes(noteData:Int = 0, lastY:Float) //This turns selected notes into moving notes
	{
		var originalNotes:Array<MetaNote> = [];
		var originalEvents:Array<EventMetaNote> = [];
		var movedNotes:Array<MetaNote> = [];
		var movedEvents:Array<EventMetaNote> = [];
		for (note in selectedNotes)
		{
			if(note == null) continue;

			if(!note.isEvent)
			{
				notes.remove(note);
				var secNum:Int = findSectionAtTime(note.strumTime);
				originalNotes.push(note);
				var mov:MetaNote = createNote(note.songData, secNum);
				movingNotes.add(mov);
				movedNotes.push(mov);
			}
			else
			{
				events.remove(cast (note, EventMetaNote));
				originalEvents.push(cast (note, EventMetaNote));
				var mov:EventMetaNote = createEvent(note.songData);
				movingNotes.add(mov);
				movedEvents.push(mov);
			}
		}
		selectedNotes = movingNotes.members.copy();
		isMovingNotes = true;
		movingNotesLastY = lastY;
		movingNotesLastData = noteData;
		movingNotes.sort(cast PlayState.sortByTime);
		addUndoAction(MOVE_NOTE, {originalNotes: originalNotes, originalEvents: originalEvents, movedNotes: movedNotes, movedEvents: movedEvents});
		softReloadNotes();
	}

	function stopMovingNotes() //This turns moving notes into saved notes
	{
		var pushedNotes:Array<MetaNote> = [];
		var pushedEvents:Array<EventMetaNote> = [];
		movingNotes.forEachAlive(function(note:MetaNote)
		{
			if(!note.isEvent)
			{
				notes.push(note);
				pushedNotes.push(note);
			}
			else
			{
				events.push(cast (note, EventMetaNote));
				pushedEvents.push(cast (note, EventMetaNote));
			}
		});
		notes.sort(PlayState.sortByTime);
		events.sort(PlayState.sortByTime);
		movingNotes.clear();
		isMovingNotes = false;
		softReloadNotes();
	}

	function makeNoteDataCopy(originalData:Array<Dynamic>, isEvent:Bool)
	{
		var dataCopy:Array<Dynamic> = originalData.copy();
		if(isEvent)
		{
			var eventGrp:Array<Array<Dynamic>> = cast dataCopy[1].copy();
			for (num => subEvent in eventGrp)
				eventGrp[num] = subEvent.copy();

			dataCopy[1] = eventGrp;
		}
		return dataCopy;
	}

	function updateScrollY()
	{
		var secStartTime:Null<Float> = cast cachedSectionTimes[curSec];
		var secCrochet:Null<Float> = cast cachedSectionCrochets[curSec];
		var secRows:Null<Float> = cast cachedSectionRow[curSec];
		if(secStartTime == null || secCrochet == null || secRows == null) return;

		scrollY = (((Conductor.songPosition - secStartTime) / secCrochet * GRID_SIZE * 4) + (secRows * GRID_SIZE)) * curZoom - FlxG.height/2;
	}

	function updateSelectionBox()
	{
		var diffX:Float = FlxG.mouse.screenX - selectionStart.x;
		var diffY:Float = FlxG.mouse.screenY - selectionStart.y;
		selectionBox.setPosition(selectionStart.x, selectionStart.y);

		if(diffX < 0) //Fixes negative X scale
		{
			diffX = Math.abs(diffX);
			selectionBox.x -= diffX;
		}
		if(diffY < 0) //Fixes negative Y scale
		{
			diffY = Math.abs(diffY);
			selectionBox.y -= diffY;
		}
		selectionBox.scale.set(diffX, diffY);
		selectionBox.updateHitbox();
	}

	function showOutput(message:String, isError:Bool = false)
	{
		trace(message);
		outputTxt.text = message;
		outputTxt.y = FlxG.height - outputTxt.height - 30;
		outputAlpha = 4;
		if(isError)
		{
			FlxG.sound.play(Paths.sound('cancelMenu'), 0.6);
			outputTxt.color = FlxColor.RED;
		}
		else
		{
			FlxG.sound.play(Paths.sound('scrollMenu'), 0.6);
			outputTxt.color = FlxColor.WHITE;
		}
	}

	function resetSelectedNotes()
	{
		for (note in selectedNotes)
		{
			if(note == null || !note.exists) continue;

			note.colorTransform.redMultiplier = note.colorTransform.greenMultiplier = note.colorTransform.blueMultiplier = 1;
			if(note.animation.curAnim != null) note.animation.curAnim.curFrame = 0;
			if(note.isEvent)
			{
				var ev:EventMetaNote = cast (note, EventMetaNote);
				if(ev.selectedSubEvent != -1)
				{
					ev.selectedSubEvent = -1;
					ev.updateEventText();
				}
			}
		}
		selectedNotes = [];
		onSelectNote();
		forceDataUpdate = true;
	}

	function onSelectNote()
	{
		if(selectedNotes.length == 1)
		{
			var note:MetaNote = selectedNotes[0];
			strumTimeStepper.value = note.strumTime;
			if(!note.isEvent)
			{
				susLengthLastVal = susLengthStepper.value = note.sustainLength;
				noteTypeDropDown.selectedIndex = Std.int(Math.max(0, noteTypes.indexOf(note.noteType)));
			}
			else
			{
				susLengthLastVal = susLengthStepper.value = 0;
				noteTypeDropDown.selectedLabel = '';
			}
		}
		else if(selectedNotes.length > 1)
		{
			susLengthStepper.min = -susLengthStepper.max;
			susLengthLastVal = susLengthStepper.value = 0;
			strumTimeStepper.value = selectedNotes[0].strumTime;
			noteTypeDropDown.selectedLabel = '';
		}
		updateSelectedEventText();
		forceDataUpdate = true;
	}

	function updateSelectedEventText()
	{
		if(_lastHighlightedEvent != null && (selectedNotes.length != 1 || selectedNotes[0] != _lastHighlightedEvent))
		{
			if(_lastHighlightedEvent.exists && _lastHighlightedEvent.selectedSubEvent != -1)
			{
				_lastHighlightedEvent.selectedSubEvent = -1;
				_lastHighlightedEvent.updateEventText();
			}
			_lastHighlightedEvent = null;
		}

		if(selectedEventText == null) return;

		_updatingEventUI = true;
		if(selectedNotes.length == 1 && selectedNotes[0].isEvent)
		{
			var eventNote:EventMetaNote = cast (selectedNotes[0], EventMetaNote);
			if(eventNote.events.length < 1)
				setEventSubEvents(eventNote, [['', '', '']]);

			curEventSelected = Std.int(FlxMath.bound(curEventSelected, 0, eventNote.events.length - 1));
			selectedEventText.text = 'Stack: ${curEventSelected + 1}/${eventNote.events.length}';
			selectedEventText.visible = true;

			if(eventNote.selectedSubEvent != curEventSelected)
			{
				eventNote.selectedSubEvent = curEventSelected;
				eventNote.updateEventText();
			}
			_lastHighlightedEvent = eventNote;

			var myEvent:Array<String> = eventNote.events[curEventSelected];
			if(myEvent != null)
			{
				var eventName:String = (myEvent[0] != null) ? myEvent[0] : '';
				var foundIdx:Int = 0;
				for (num => event in eventsList)
				{
					if(event[0] == eventName)
					{
						foundIdx = num;
						break;
					}
				}
				eventDropDown.selectedIndex = foundIdx;
				eventDescriptionText.text = (eventsList[foundIdx] != null && eventsList[foundIdx][1] != null) ? eventsList[foundIdx][1] : '';
				value1InputText.text = (myEvent[1] != null) ? myEvent[1] : '';
				value2InputText.text = (myEvent[2] != null) ? myEvent[2] : '';
			}
		}
		else
		{
			var selEvs = getSelectedEventNotes();
			if(selEvs.length > 0)
			{
				selectedEventText.text = '${selEvs.length} Cells Sel.';
				eventDropDown.selectedLabel = '';
				value1InputText.text = '';
				value2InputText.text = '';
			}
			else
				selectedEventText.text = 'New Event';
			selectedEventText.visible = true;
		}
		_updatingEventUI = false;
		refreshEventStackUI();
	}

	function createGrids()
	{
		var stripes:Array<Int> = null;
		if(prevGridBg != null)
		{
			stripes = prevGridBg.stripes;
			gridGroup.clear();
			prevGridBg = FlxDestroyUtil.destroy(prevGridBg);
			gridBg = FlxDestroyUtil.destroy(gridBg);
			nextGridBg = FlxDestroyUtil.destroy(nextGridBg);
		}

		var columnCount:Int = (GRID_COLUMNS_PER_PLAYER * GRID_PLAYERS) + (SHOW_EVENT_COLUMN ? 1 : 0);
		gridBg = new ChartingGridSprite(columnCount, gridColors[0], gridColors[1]);
		gridBg.screenCenter(X);

		prevGridBg = new ChartingGridSprite(columnCount, gridColorsOther[0], gridColorsOther[1]);
		nextGridBg = new ChartingGridSprite(columnCount, gridColorsOther[0], gridColorsOther[1]);
		prevGridBg.x = nextGridBg.x = gridBg.x;
		prevGridBg.stripes = nextGridBg.stripes = gridBg.stripes = stripes;

		gridBg.scrollFactor.x = 1;
		prevGridBg.scrollFactor.x = 1;
		nextGridBg.scrollFactor.x = 1;
		gridGroup.add(prevGridBg);
		gridGroup.add(nextGridBg);
		gridGroup.add(gridBg);
	}

	inline function gridToLineID(gridIdx:Int):Int
		return (gridIdx == 0) ? 1 : (gridIdx == 1 ? 0 : gridIdx);

	function syncGridPlayers():Void
	{
		if(PlayState.SONG != null && PlayState.SONG.strumLines != null && PlayState.SONG.strumLines.length >= 2)
			GRID_PLAYERS = PlayState.SONG.strumLines.length;
		else
			GRID_PLAYERS = 2;
	}

	function ensureStrumLines():Array<StrumLineData>
	{
		if(PlayState.SONG.strumLines == null || PlayState.SONG.strumLines.length < 2)
		{
			PlayState.SONG.strumLines = [
				{characters: [PlayState.SONG.player2], type: 0, visible: true, strumScale: 1},
				{characters: [PlayState.SONG.player1], type: 1, visible: true, strumScale: 1}
			];
		}
		return PlayState.SONG.strumLines;
	}

	function rebuildGridElements():Void
	{
		for (strum in strumLineNotes.members)
			if (strum != null) strum.destroy();
		strumLineNotes.clear();
		var startX:Float = gridBg.x + (SHOW_EVENT_COLUMN ? GRID_SIZE : 0);
		var startY:Float = FlxG.height / 2;

		for (i in 0...Std.int(GRID_PLAYERS * GRID_COLUMNS_PER_PLAYER))
		{
			var note:StrumNote = new StrumNote(startX + (GRID_SIZE * i), startY, i % GRID_COLUMNS_PER_PLAYER, 0);
			note.scrollFactor.set(1, 0);
			note.playAnim('static');
			note.alpha = (FlxG.sound.music != null && FlxG.sound.music.playing) ? 1 : 0.4;
			note.updateHitbox();
			if(note.width > note.height) note.setGraphicSize(GRID_SIZE);
			else note.setGraphicSize(0, GRID_SIZE);
			note.updateHitbox();
			note.x += GRID_SIZE / 2 - note.width / 2;
			note.y += GRID_SIZE / 2 - note.height / 2;
			strumLineNotes.add(note);
		}

		iconsGroup.clear();
		for (icon in icons)
			icon.destroy();
		icons = [];

		var columns:Int = 0;
		var iconX:Float = gridBg.x;
		var iconY:Float = 50;
		if(SHOW_EVENT_COLUMN)
		{
			if(eventIcon != null)
				eventIcon.x = iconX + (GRID_SIZE * 0.5) - eventIcon.width / 2;
			iconX += GRID_SIZE;
			columns++;
		}

		var gridStripes:Array<Int> = [];
		for (i in 0...GRID_PLAYERS)
		{
			if(columns > 0) gridStripes.push(columns);
			columns += GRID_COLUMNS_PER_PLAYER;

			var icon:HealthIcon = new HealthIcon();
			icon.autoAdjustOffset = false;
			icon.y = iconY;
			icon.alpha = 0.6;
			icon.scrollFactor.set(1, 0);
			icon.scale.set(0.3, 0.3);
			icon.updateHitbox();
			icon.ID = i + 1;
			iconsGroup.add(icon);
			icons.push(icon);

			icon.x = iconX + GRID_SIZE * (GRID_COLUMNS_PER_PLAYER / 2) - icon.width / 2;
			iconX += GRID_SIZE * GRID_COLUMNS_PER_PLAYER;
		}
		prevGridBg.stripes = nextGridBg.stripes = gridBg.stripes = gridStripes;
	}

	function rebuildGridLayout():Void
	{
		createGrids();

		waveformSprite.x = gridBg.x + (SHOW_EVENT_COLUMN ? GRID_SIZE : 0);
		vortexIndicator.x = gridBg.x - GRID_SIZE;
		eventLockOverlay.x = gridBg.x;
		timeLine.x = gridBg.x;
		timeLine.setGraphicSize(Std.int(gridBg.width), 4);
		timeLine.updateHitbox();

		rebuildGridElements();

		for (note in notes)
			if(note != null) positionNoteXByData(note);

		for (event in events)
		{
			if(event == null) continue;
			event.x = gridBg.x;
			event.eventText.x = event.x - event.eventText.width - 10;
		}

		loadSection();
		updateHeads(true);
		scrollX = clampScrollX(scrollX);
	}

	function clampScrollX(val:Float):Float
	{
		if(gridBg == null) return 0;
		var minX:Float = Math.min(0, gridBg.x - 100);
		var maxX:Float = Math.max(0, (gridBg.x + gridBg.width) - FlxG.width + 380);
		return FlxMath.bound(val, minX, maxX);
	}

	function focusLineInGrid(lineID:Int):Void
	{
		if(gridBg == null) return;
		var gridIdx:Int = (lineID == 1) ? 0 : (lineID == 0 ? 1 : lineID);
		var lineCenter:Float = gridBg.x + (SHOW_EVENT_COLUMN ? GRID_SIZE : 0) + (gridIdx + 0.5) * GRID_COLUMNS_PER_PLAYER * GRID_SIZE;
		scrollX = clampScrollX(lineCenter - (FlxG.width - 340) / 2);
	}

	var cachedSectionRow:Array<Int>;
	var cachedSectionTimes:Array<Float>;
	var cachedSectionCrochets:Array<Float>;
	var cachedSectionBPMs:Array<Float>;
	function loadChart(song:SwagSong)
	{
		PlayState.SONG = song;
		StageData.loadDirectory(PlayState.SONG);
		Conductor.bpm = PlayState.SONG.bpm;
	}

	function loadMusic(?killAudio:Bool = false)
	{
		setSongPlaying(false);
		var time:Float = Conductor.songPosition;

		if(killAudio)
		{
			var sndsToKill:Array<String> = [];
			for (key => snd in Paths.currentTrackedSounds)
			{
				if(key.contains('/songs/${Paths.formatToSongPath(PlayState.SONG.song)}/') && snd != null)
				{
					sndsToKill.push(key);
					MemoryManager.disposeSound(snd, key);
				}
			}

			for (key in sndsToKill)
			{
				Paths.currentTrackedSounds.remove(key);
				Paths.localTrackedAssets.remove(key);
			}
		}

		try
		{
			FlxG.sound.playMusic(Paths.inst(PlayState.SONG.song), 0);
			FlxG.sound.music.pause();
			FlxG.sound.music.time = time;
			FlxG.sound.music.onComplete = (function() songFinished = true);
		}
		catch(e:Exception)
		{
			FlxG.log.error('Error loading song: $e');
			return;
		}

		for (track in allVoiceTracks)
		{
			if(track != null && track != vocals && track != opponentVocals)
			{
				track.stop();
				FlxG.sound.list.remove(track, true);
				track.destroy();
			}
		}
		allVoiceTracks = [];
		voiceTrackLabels = [];
		lineVoices = [];

		@:privateAccess vocals.cleanup(true);
		@:privateAccess opponentVocals.cleanup(true);

		if (PlayState.SONG.needsVoices)
		{
			var trackCache:Map<String, FlxSound> = new Map();

			function resolveVoice(suffix:String, fallbackToMain:Bool, preferredSlot:FlxSound, label:String):FlxSound
			{
				if(suffix == null) return null;
				var trimmed:String = suffix.trim();
				if(trimmed == '-' || trimmed.toLowerCase() == 'none') return null;

				var key:String = (trimmed.length > 0) ? trimmed.toLowerCase() : '__main__';
				if(trackCache.exists(key)) return trackCache.get(key);

				var snd:Sound = null;
				try
				{
					snd = (trimmed.length > 0) ? Paths.voices(PlayState.SONG.song, trimmed) : Paths.voices(PlayState.SONG.song);
					if((snd == null || snd.length <= 0) && fallbackToMain && trimmed.length > 0)
					{
						key = '__main__';
						if(trackCache.exists(key)) return trackCache.get(key);
						snd = Paths.voices(PlayState.SONG.song);
					}
				}
				catch (e:Dynamic) {}

				if(snd == null || snd.length <= 0) return null;

				var trk:FlxSound = (preferredSlot != null && !allVoiceTracks.contains(preferredSlot)) ? preferredSlot : new FlxSound();
				if(trk != vocals && trk != opponentVocals)
				{
					trk.autoDestroy = false;
					trk.looped = true;
					FlxG.sound.list.add(trk);
				}
				trk.loadEmbedded(snd);
				trk.volume = 0;
				trk.play();
				trk.pause();
				trk.time = time;

				allVoiceTracks.push(trk);
				voiceTrackLabels.push(label);
				trackCache.set(key, trk);
				return trk;
			}

			var playerFile:String = (characterData.vocalsP1 == null || characterData.vocalsP1.length < 1) ? 'Player' : characterData.vocalsP1;
			var oppFile:String = (characterData.vocalsP2 == null || characterData.vocalsP2.length < 1) ? 'Opponent' : characterData.vocalsP2;
			var lines = PlayState.SONG.strumLines;

			for (lineID in 0...GRID_PLAYERS)
			{
				var gridIdx:Int = (lineID == 1) ? 0 : (lineID == 0 ? 1 : lineID);
				var customSuffix:String = (lines != null && lines[lineID] != null) ? lines[lineID].vocalsSuffix : null;
				var charVoc:String = (gridIdx < lineCharVocals.length) ? lineCharVocals[gridIdx] : '';
				var trk:FlxSound = null;

				if(customSuffix != null)
				{
					var lbl:String = (customSuffix.trim().length > 0) ? 'Voices-${customSuffix.trim()}' : 'Voices (Main)';
					trk = resolveVoice(customSuffix, lineID == 1, lineID == 1 ? vocals : (lineID == 0 ? opponentVocals : null), lbl);
				}
				else if(lineID == 1)
					trk = resolveVoice(playerFile, true, vocals, 'Main Vocals ($playerFile)');
				else if(lineID == 0)
					trk = resolveVoice(oppFile, false, opponentVocals, 'Opp. Vocals ($oppFile)');
				else if(charVoc.length > 0)
					trk = resolveVoice(charVoc, false, null, 'Voices-$charVoc');

				lineVoices.push(trk);
			}
		}

		#if DISCORD_ALLOWED
		DiscordClient.changePresence('Chart Editor', 'Song: ' + PlayState.SONG.song);
		#end

		updateAudioVolume();
		setPitch();
		_cacheSections();
	}

	function onSongComplete()
	{
		trace('song completed');
		setSongPlaying(false);
		Conductor.songPosition = FlxG.sound.music.time = vocals.time = opponentVocals.time = FlxG.sound.music.length - 1;
		for (trk in allVoiceTracks) if(trk != null) trk.time = FlxG.sound.music.time;
		curSec = PlayState.SONG.notes.length - 1;
		forceDataUpdate = true;
	}

	function updateAudioVolume()
	{
		FlxG.sound.music.volume = instMuteCheckBox.checked ? 0 : instVolumeStepper.value;
		var pVol:Float = playerMuteCheckBox.checked ? 0 : playerVolumeStepper.value;
		var oVol:Float = opponentMuteCheckBox.checked ? 0 : opponentVolumeStepper.value;
		vocals.volume = pVol;
		opponentVocals.volume = oVol;
		for (trk in allVoiceTracks)
			if(trk != null && trk != vocals && trk != opponentVocals)
				trk.volume = oVol;
	}

	var playbackRate:Float = 1;
	function setPitch(?value:Null<Float>)
	{
		#if FLX_PITCH
		if(value == null) value = playbackRate;
		FlxG.sound.music.pitch = value;
		vocals.pitch = value;
		opponentVocals.pitch = value;
		for (trk in allVoiceTracks)
			if(trk != null) trk.pitch = value;
		#end
	}

	function setSongPlaying(doPlay:Bool)
	{
		if(FlxG.sound.music == null) return;

		if(doPlay)
		{
			FlxG.sound.music.play();
			for (trk in allVoiceTracks)
			{
				if(trk != null && FlxG.sound.music.time < trk.length)
					trk.play(true, FlxG.sound.music.time);
			}
			updateAudioVolume();
		}
		else
		{
			FlxG.sound.music.pause();
			for (trk in allVoiceTracks)
				if(trk != null) trk.pause();
		}

		for (note in strumLineNotes)
		{
			note.alpha = doPlay ? 1 : 0.4;
			if(!doPlay)
			{
				note.playAnim('static');
				note.resetAnim = 0;
			}
		}
	}

	function reloadNotes()
	{
		selectedNotes = [];
		for (note in notes) if(note != null) note.destroy();
		for (event in events) if(event != null) event.destroy();
		notes = [];
		events = [];
		undoActions = [];

		for (secNum => section in PlayState.SONG.notes)
			for (note in section.sectionNotes)
				if(note != null)
					notes.push(createNote(note, secNum));

		for (eventNum => event in PlayState.SONG.events)
			if(event != null && (cachedSectionTimes.length < 1 || event[0] < cachedSectionTimes[cachedSectionTimes.length-1])) //dont spawn events over the time limit
				events.push(createEvent(event));

		notes.sort(PlayState.sortByTime);
		events.sort(PlayState.sortByTime);

		trace('Note count: ${notes.length}');
		trace('Events count: ${events.length}');
		loadSection();
	}

	function createNote(note:Dynamic, ?secNum:Null<Int> = null)
	{
		if(secNum == null) secNum = curSec;
		var section = PlayState.SONG.notes[secNum];

		var daStrumTime:Float = note[0];
		var daNoteData:Int = Std.int(note[1] % GRID_COLUMNS_PER_PLAYER);
		var rawData:Int = Std.int(note[1]);
		var lineID:Int = (rawData < GRID_COLUMNS_PER_PLAYER) ? 1 : (rawData < GRID_COLUMNS_PER_PLAYER * 2 ? 0 : Std.int(rawData / GRID_COLUMNS_PER_PLAYER));
		var gottaHitNote:Bool = (PlayState.SONG.strumLines != null && PlayState.SONG.strumLines[lineID] != null)
			? (PlayState.SONG.strumLines[lineID].type == 1)
			: (rawData < GRID_COLUMNS_PER_PLAYER);

		var swagNote:MetaNote = new MetaNote(daStrumTime, daNoteData, note);
		swagNote.mustPress = gottaHitNote;
		swagNote.setSustainLength(note[2], cachedSectionCrochets[secNum] / 4, curZoom);
		swagNote.gfNote = (section.gfSection && gottaHitNote == section.mustHitSection);
		swagNote.noteType = note[3];
		var txt:FlxText = swagNote.findNoteTypeText(swagNote.noteType != null ? noteTypes.indexOf(swagNote.noteType) : 0);
		if(txt != null)
		{
			txt.visible = showNoteTypeLabels;
			txt.scrollFactor.x = 1;
		}

		swagNote.updateHitbox();
		if(swagNote.width > swagNote.height)
			swagNote.setGraphicSize(GRID_SIZE);
		else
			swagNote.setGraphicSize(0, GRID_SIZE);

		swagNote.updateHitbox();
		swagNote.active = false;
		positionNoteXByData(swagNote);
		positionNoteYOnTime(swagNote, secNum);
		return swagNote;
	}

	function createEvent(event:Dynamic)
	{
		var daStrumTime:Float = event[0];
		var swagEvent:EventMetaNote = new EventMetaNote(daStrumTime, event);
		swagEvent.x = gridBg.x;
		swagEvent.eventText.x = swagEvent.x - swagEvent.eventText.width - 10;
		swagEvent.active = false;

		positionNoteYOnTime(swagEvent, findSectionAtTime(daStrumTime));
		return swagEvent;
	}

	function _cacheSections()
	{
		var time:Float = 0;
		var row:Int = 0;
		cachedSectionRow = [];
		cachedSectionTimes = [];
		cachedSectionCrochets = [];
		cachedSectionBPMs = [];

		if(PlayState.SONG == null)
		{
			cachedSectionRow.push(0);
			cachedSectionTimes.push(0);
			cachedSectionCrochets.push(0);
			cachedSectionBPMs.push(0);
			return;
		}

		var bpm:Float = PlayState.SONG.bpm;
		var reachedLimit:Bool = false;
		for (secNum => section in PlayState.SONG.notes)
		{
			var secs:Null<Float> = cast section.sectionBeats;
			if(secs == null || Math.isNaN(secs) || secs <= 0) section.sectionBeats = 4;
	
			if(section.changeBPM) bpm = section.bpm;
			var beat:Float = Conductor.calculateCrochet(bpm);
			//trace(secBPM, beat);
			
			cachedSectionRow.push(row);
			cachedSectionTimes.push(time);
			cachedSectionCrochets.push(beat);
			cachedSectionBPMs.push(bpm);

			var lastTime:Float = time;
			var rowRound:Int = Math.round(4 * section.sectionBeats);
			row += rowRound;
			time += beat * (rowRound / 4);

			for (note in section.sectionNotes)
			{
				if(secNum > 0 && note[0] < lastTime) note[0] = lastTime;
				else if(secNum < PlayState.SONG.notes.length && note[0] >= time - 0.000001) note[0] = time - 0.000001;
			}

			if(FlxG.sound.music != null && time >= FlxG.sound.music.length)
			{
				var lastSectionNum:Int = PlayState.SONG.notes.length - 1;
				if(secNum < lastSectionNum) //Delete extra sections
				{
					while(PlayState.SONG.notes.length - 1 > secNum)
					{
						PlayState.SONG.notes.pop();
					}
	
					trace('breaking at section $secNum');
					reachedLimit = true;
					break;
				}
				else if(secNum == lastSectionNum)
				{
					trace('reached limit at section $secNum');
					reachedLimit = true;
				}
			}
		}

		if(FlxG.sound.music != null && !reachedLimit) //Created sections to fill blank space
		{
			var lastSection = PlayState.SONG.notes[PlayState.SONG.notes.length-1];
			var beat:Float = Conductor.calculateCrochet(bpm);
			var sectionBeats:Float = lastSection != null ? lastSection.sectionBeats : 4;
			var rowRound:Int = Math.round(4 * sectionBeats);
			var timeAdd:Float = beat * (rowRound / 4);
			var mustHitSec:Bool = lastSection != null ? lastSection.mustHitSection : true;
			var changeBpmSec:Bool = lastSection != null ? lastSection.changeBPM : false;
			var altAnimSec:Bool = lastSection != null ? lastSection.altAnim : false;
			var gfSec:Bool = lastSection != null ? lastSection.gfSection : false;

			while(!reachedLimit)
			{
				PlayState.SONG.notes.push({
					sectionNotes: [],
					sectionBeats: sectionBeats,
					mustHitSection: mustHitSec,
					bpm: bpm,
					changeBPM: changeBpmSec,
					altAnim: altAnimSec,
					gfSection: gfSec
				});

				cachedSectionRow.push(row);
				cachedSectionTimes.push(time);
				cachedSectionCrochets.push(beat);
				cachedSectionBPMs.push(bpm);

				row += rowRound;
				time += timeAdd;

				if(time >= FlxG.sound.music.length)
				{
					trace('created sections until ${PlayState.SONG.notes.length-1}');
					reachedLimit = true;
				}
			}
		}
		cachedSectionRow.push(row);
		cachedSectionTimes.push(time);
	}

	var showPreviousSection:Bool = true;
	var showNextSection:Bool = true;
	var showNoteTypeLabels:Bool = true;
	var forceDataUpdate:Bool = true;
	function loadSection(?sec:Null<Int> = null)
	{
		if(sec != null) curSec = sec;
		curSec = Std.int(FlxMath.bound(curSec, 0, PlayState.SONG.notes.length-1));
		Conductor.bpm = cachedSectionBPMs[curSec];

		var hei:Float = 0;
		if(curSec > 0)
		{
			prevGridBg.y = cachedSectionRow[curSec-1] * GRID_SIZE * curZoom;
			prevGridBg.rows = 4 * PlayState.SONG.notes[curSec-1].sectionBeats * curZoom;
			prevGridBg.visible = showPreviousSection;
			hei += prevGridBg.height;
			eventLockOverlay.y = prevGridBg.y;
		}
		else prevGridBg.visible = false;

		if(curSec < PlayState.SONG.notes.length - 1)
		{
			nextGridBg.y = cachedSectionRow[curSec+1] * GRID_SIZE * curZoom;
			nextGridBg.rows = 4 * PlayState.SONG.notes[curSec+1].sectionBeats * curZoom;
			nextGridBg.visible = showNextSection;
			hei += nextGridBg.height;
		}
		else nextGridBg.visible = false;

		gridBg.y = cachedSectionRow[curSec] * GRID_SIZE * curZoom;
		gridBg.rows = 4 * PlayState.SONG.notes[curSec].sectionBeats * curZoom;
		hei += gridBg.height;

		if(!prevGridBg.visible) eventLockOverlay.y = gridBg.y;
		eventLockOverlay.scale.y = hei;
		eventLockOverlay.updateHitbox();

		softReloadNotes();
		updateHeads();

		var sec = getCurChartSection();
		if(sec != null)
		{
			updateCamTargetList();
			mustHitCheckBox.checked = sec.mustHitSection;
			gfSectionCheckBox.checked = sec.gfSection;
			altAnimSectionCheckBox.checked = sec.altAnim;
			changeBpmCheckBox.checked = sec.changeBPM;
			changeBpmStepper.value = Conductor.bpm;
			beatsPerSecStepper.value = sec.sectionBeats;

			strumTimeStepper.step = Conductor.stepCrochet;
			susLengthStepper.step = cachedSectionCrochets[curSec] / 4 / 2;
			susLengthStepper.max = susLengthStepper.step * 128;
			if(selectedNotes.length > 1) susLengthStepper.min = -susLengthStepper.max;
			else susLengthStepper.min = 0;
		}
		prevGridBg.vortexLineEnabled = gridBg.vortexLineEnabled = nextGridBg.vortexLineEnabled = vortexEnabled;
		prevGridBg.vortexLineSpace = gridBg.vortexLineSpace = nextGridBg.vortexLineSpace = GRID_SIZE * 4 * curZoom;
		updateWaveform();
	}

	function findSectionAtTime(time:Float):Int
	{
		var len:Int = PlayState.SONG.notes.length;
		if(len <= 1 || cachedSectionTimes == null || cachedSectionTimes.length <= 1) return 0;
		var lo:Int = 0;
		var hi:Int = Std.int(Math.min(len - 1, cachedSectionTimes.length - 1));
		while(lo < hi)
		{
			var mid:Int = (lo + hi + 1) >> 1;
			if(cachedSectionTimes[mid] <= time) lo = mid;
			else hi = mid - 1;
		}
		return lo;
	}

	function findNoteIndex(minTime:Float):Int
	{
		var lo:Int = 0;
		var hi:Int = notes.length;
		while(lo < hi)
		{
			var mid:Int = (lo + hi) >> 1;
			if(notes[mid] == null || notes[mid].strumTime < minTime) lo = mid + 1;
			else hi = mid;
		}
		return lo;
	}

	function findEventIndex(minTime:Float):Int
	{
		var lo:Int = 0;
		var hi:Int = events.length;
		while(lo < hi)
		{
			var mid:Int = (lo + hi) >> 1;
			if(events[mid] == null || events[mid].strumTime < minTime) lo = mid + 1;
			else hi = mid;
		}
		return lo;
	}

	function changeGridZoom(dir:Int):Void
	{
		var idx:Int = zoomList.indexOf(curZoom);
		var nextIdx:Int = Std.int(FlxMath.bound(idx + dir, 0, zoomList.length - 1));
		if(nextIdx == idx) return;

		curZoom = zoomList[nextIdx];
		notes.sort(PlayState.sortByTime);
		var noteSec:Int = 0;
		for (note in notes)
		{
			if(note == null) continue;
			while(noteSec + 1 < PlayState.SONG.notes.length && cachedSectionTimes[noteSec + 1] <= note.strumTime)
				noteSec++;
			positionNoteYOnTime(note, noteSec);
			if(note.hasSustain) note.updateSustainToZoom(cachedSectionCrochets[noteSec] / 4, curZoom);
		}
		for (event in events)
		{
			if(event == null) continue;
			positionNoteYOnTime(event, findSectionAtTime(event.strumTime));
		}
		loadSection();
		showOutput('Zoom: ${Math.round(curZoom * 100)}%');
		updateScrollY();
	}

	function toggleUI():Void
	{
		uiHidden = !uiHidden;
		mainBox.visible = mainBox.active = !uiHidden;
		infoBox.visible = infoBox.active = !uiHidden;
		upperBox.visible = upperBox.active = !uiHidden;
		if(uiHidden)
		{
			upperBox.isMinimized = true;
			upperBox.bg.visible = false;
		}
		showOutput(uiHidden ? 'UI Hidden (H to restore)' : 'UI Restored');
	}

	function cycleWaveformTarget():Void
	{
		waveformEnabled = true;
		chartEditorSave.data.waveformEnabled = true;

		if(waveformTarget == INST)
		{
			waveformTarget = PER_LINE;
			showOutput('Waveform: Per-Line Voices');
		}
		else if(waveformTarget == PER_LINE)
		{
			if(allVoiceTracks.length > 0)
			{
				waveformTarget = CUSTOM;
				waveformVoiceIndex = 0;
				showOutput('Waveform: ${voiceTrackLabels[0]}');
			}
			else
			{
				waveformTarget = INST;
				showOutput('Waveform: Instrumental');
			}
		}
		else if(waveformTarget == CUSTOM && waveformVoiceIndex + 1 < allVoiceTracks.length)
		{
			waveformVoiceIndex++;
			showOutput('Waveform: ${voiceTrackLabels[waveformVoiceIndex]}');
		}
		else
		{
			waveformTarget = INST;
			showOutput('Waveform: Instrumental');
		}

		chartEditorSave.data.waveformTarget = waveformTarget;
		updateWaveform();
	}

	function pasteAtPlayhead():Void
	{
		if(copiedNotes.length == 0 && copiedEvents.length == 0)
		{
			showOutput('Nothing to paste!', true);
			return;
		}
		var secStart:Float = cachedSectionTimes[curSec];
		var step:Float = (cachedSectionCrochets[curSec] / 4) / (curQuant / 16);
		var baseTime:Float = secStart + Math.round((Conductor.songPosition - secStart) / step) * step;

		selectionBox.visible = false;
		stopMovingNotes();
		resetSelectedNotes();

		var nts:Array<MetaNote> = [];
		var evs:Array<EventMetaNote> = [];
		for (note in copiedNotes)
		{
			if(note == null) continue;
			var dataCopy:Array<Dynamic> = makeNoteDataCopy(note, false);
			dataCopy[0] += baseTime;
			var created:MetaNote = createNote(dataCopy, findSectionAtTime(dataCopy[0]));
			notes.push(created);
			selectedNotes.push(created);
			nts.push(created);
		}
		for (event in copiedEvents)
		{
			if(event == null) continue;
			var dataCopy:Array<Dynamic> = makeNoteDataCopy(event, true);
			dataCopy[0] += baseTime;
			var created:EventMetaNote = createEvent(dataCopy);
			events.push(created);
			selectedNotes.push(created);
			evs.push(created);
		}
		if(nts.length > 0) notes.sort(PlayState.sortByTime);
		if(evs.length > 0) events.sort(PlayState.sortByTime);
		softReloadNotes();
		onSelectNote();
		addUndoAction(ADD_NOTE, {notes: nts, events: evs});
		showOutput('Pasted ${nts.length + evs.length} at playhead');
	}

	function softReloadNotes(onlyCurrent:Bool = false)
	{
		if(!onlyCurrent) behindRenderedNotes.clear();
		curRenderedNotes.clear();

		var minTime:Float = getMinNoteTime(curSec);
		var maxTime:Float = getMaxNoteTime(curSec);
		var curStepC:Float = cachedSectionCrochets[curSec] / 4;

		var i:Int = findNoteIndex(minTime);
		sectionFirstNoteID = i;
		while(i < notes.length)
		{
			var note:MetaNote = notes[i++];
			if(note == null) continue;
			if(note.strumTime >= maxTime) break;

			curRenderedNotes.add(note);
			note.alpha = (note.strumTime >= Conductor.songPosition) ? 1 : 0.6;
			if(note.hasSustain) note.updateSustainToZoom(curStepC, curZoom);
		}

		if(SHOW_EVENT_COLUMN)
		{
			var ei:Int = findEventIndex(minTime);
			sectionFirstEventID = ei;
			while(ei < events.length)
			{
				var event:EventMetaNote = events[ei++];
				if(event == null) continue;
				if(event.strumTime >= maxTime) break;

				curRenderedNotes.add(event);
				event.alpha = (event.strumTime >= Conductor.songPosition) ? 1 : 0.6;
				event.eventText.visible = true;
			}
		}

		if(!onlyCurrent && (showPreviousSection || showNextSection))
		{
			if(prevGridBg.visible && curSec > 0)
			{
				var pMin:Float = getMinNoteTime(curSec - 1);
				var pMax:Float = getMaxNoteTime(curSec - 1);
				var pStep:Float = cachedSectionCrochets[curSec - 1] / 4;
				var pi:Int = findNoteIndex(pMin);
				while(pi < notes.length)
				{
					var note:MetaNote = notes[pi++];
					if(note == null) continue;
					if(note.strumTime >= pMax) break;

					behindRenderedNotes.add(note);
					note.alpha = 0.4;
					if(note.hasSustain) note.updateSustainToZoom(pStep, curZoom);
				}
				if(SHOW_EVENT_COLUMN)
				{
					var pei:Int = findEventIndex(pMin);
					while(pei < events.length)
					{
						var ev:EventMetaNote = events[pei++];
						if(ev == null) continue;
						if(ev.strumTime >= pMax) break;

						behindRenderedNotes.add(ev);
						ev.alpha = 0.4;
						ev.eventText.visible = false;
					}
				}
			}

			if(nextGridBg.visible && curSec + 1 < PlayState.SONG.notes.length)
			{
				var nMin:Float = getMinNoteTime(curSec + 1);
				var nMax:Float = getMaxNoteTime(curSec + 1);
				var nStep:Float = cachedSectionCrochets[curSec + 1] / 4;
				var ni:Int = findNoteIndex(nMin);
				while(ni < notes.length)
				{
					var note:MetaNote = notes[ni++];
					if(note == null) continue;
					if(note.strumTime >= nMax) break;

					behindRenderedNotes.add(note);
					note.alpha = 0.4;
					if(note.hasSustain) note.updateSustainToZoom(nStep, curZoom);
				}
				if(SHOW_EVENT_COLUMN)
				{
					var nei:Int = findEventIndex(nMin);
					while(nei < events.length)
					{
						var ev:EventMetaNote = events[nei++];
						if(ev == null) continue;
						if(ev.strumTime >= nMax) break;

						behindRenderedNotes.add(ev);
						ev.alpha = 0.4;
						ev.eventText.visible = false;
					}
				}
			}
		}
	}

	function getMinNoteTime(sec:Int)
	{
		var minTime:Float = Math.NEGATIVE_INFINITY;
		if(sec > 0)
			minTime = cachedSectionTimes[sec];
		return minTime;
	}

	function getMaxNoteTime(sec:Int)
	{
		var maxTime:Float = Math.POSITIVE_INFINITY;
		if(sec < cachedSectionTimes.length)
			maxTime = cachedSectionTimes[sec + 1];
		return maxTime;
	}

	function positionNoteXByData(note:MetaNote, ?data:Null<Int> = null)
	{
		if(data == null) data = note.songData[1];

		var noteX:Float = gridBg.x + (GRID_SIZE - note.width) / 2;
		if(SHOW_EVENT_COLUMN) noteX += GRID_SIZE;

		noteX += GRID_SIZE * data;
		note.x = noteX;
		//trace(gridBg.x, noteX);
	}

	function positionNoteYOnTime(note:MetaNote, section:Int)
	{
		var time:Float = note.strumTime - cachedSectionTimes[section];
		var noteY:Float = (time / cachedSectionCrochets[section]) * GRID_SIZE * 4 * curZoom;
		noteY += cachedSectionRow[section] * GRID_SIZE * curZoom;
		noteY = Math.max(noteY, -150);
		note.y = noteY + (GRID_SIZE/2 - note.height/2);
		note.chartY = noteY;
		//trace(gridBg.y, noteY);
	}

	var characterData:Dynamic = {};
	var lineIcons:Array<String> = [];
	var lineColors:Array<FlxColor> = [];
	var lineCharVocals:Array<String> = [];
	function updateJsonData():Void
	{
		lineIcons = [];
		lineColors = [];
		lineCharVocals = [];
		for (i in 0...GRID_PLAYERS)
		{
			var charName:String = null;
			var lineID:Int = gridToLineID(i);
			if(PlayState.SONG.strumLines != null && PlayState.SONG.strumLines[lineID] != null
				&& PlayState.SONG.strumLines[lineID].characters != null && PlayState.SONG.strumLines[lineID].characters.length > 0)
			{
				charName = PlayState.SONG.strumLines[lineID].characters[0];
			}
			else
				charName = (i == 0) ? PlayState.SONG.player1 : (i == 1 ? PlayState.SONG.player2 : PlayState.SONG.gfVersion);

			var data:CharacterFile = loadCharacterFile(charName);
			var iconName:String = (data != null && data.healthicon != null) ? data.healthicon : 'face';
			lineIcons.push(iconName);

			var col:FlxColor = FlxColor.WHITE;
			if(data != null && data.healthbar_colors != null && data.healthbar_colors.length >= 3)
				col = FlxColor.fromRGB(data.healthbar_colors[0], data.healthbar_colors[1], data.healthbar_colors[2]);
			lineColors.push(col);

			var vocFile:String = (data != null && data.vocals_file != null) ? data.vocals_file : '';
			lineCharVocals.push(vocFile);

			if(i < 2)
			{
				Reflect.setField(characterData, 'iconP${i + 1}', iconName);
				Reflect.setField(characterData, 'vocalsP${i + 1}', vocFile);
			}
		}
	}
	
	var _lastSec:Int = -1;
	var _lastGfSection:Null<Bool> = null;
	var _lastCamTarget:Null<Int> = -999;
	function updateHeads(ignoreCheck:Bool = false):Void
	{
		var curSecData:SwagSection = PlayState.SONG.notes[curSec];
		var isGfSection:Bool = (curSecData != null && curSecData.gfSection == true);
		var camTarget:Null<Int> = (curSecData != null) ? curSecData.cameraTarget : null;
		if(_lastGfSection == isGfSection && _lastSec == curSec && _lastCamTarget == camTarget && !ignoreCheck) return;

		for (i in 0...icons.length)
		{
			var icon:HealthIcon = icons[i];
			var iconName:String = (i < lineIcons.length) ? lineIcons[i] : 'face';
			icon.changeIcon(iconName);
		}

		if(icons.length > 1)
		{
			var iconP1:HealthIcon = icons[0];
			var iconP2:HealthIcon = icons[1];
			var mustHitSection:Bool = (curSecData != null && curSecData.mustHitSection == true);
			if (isGfSection && camTarget == null)
			{
				if (mustHitSection) iconP1.changeIcon('gf');
				else iconP2.changeIcon('gf');
			}

			var targetLineID:Int = (camTarget != null) ? camTarget : (mustHitSection ? 1 : 0);
			var targetGridIdx:Int = (targetLineID == 1) ? 0 : (targetLineID == 0 ? 1 : targetLineID);
			targetGridIdx = Std.int(FlxMath.bound(targetGridIdx, 0, icons.length - 1));
			mustHitIndicator.x = icons[targetGridIdx].x + icons[targetGridIdx].width / 2;
		}
		_lastGfSection = isGfSection;
		_lastCamTarget = camTarget;
		_lastSec = curSec;
	}

	var playbackSlider:PsychUISlider;

	var mouseSnapCheckBox:PsychUICheckBox;
	var ignoreProgressCheckBox:PsychUICheckBox;
	var hitsoundPlayerStepper:PsychUINumericStepper;
	var hitsoundOpponentStepper:PsychUINumericStepper;
	var metronomeStepper:PsychUINumericStepper;

	var instVolumeStepper:PsychUINumericStepper;
	var instMuteCheckBox:PsychUICheckBox;
	var playerVolumeStepper:PsychUINumericStepper;
	var playerMuteCheckBox:PsychUICheckBox;
	var opponentVolumeStepper:PsychUINumericStepper;
	var opponentMuteCheckBox:PsychUICheckBox;
	function addChartingTab()
	{
		var tab_group = mainBox.getTab('Charting').menu;
		var objX = 10;
		var objY = 10;

		var txt = new FlxText(objX, objY, 280, "Any options here won't actually affect gameplay!");
		txt.alignment = CENTER;
		tab_group.add(txt);

		objY += 25;
		playbackSlider = new PsychUISlider(50, objY, function(v:Float) setPitch(playbackRate = v), 1, 0.1, 5.0, 200);
		playbackSlider.label = 'Playback Rate';
		
		objY += 60;
		mouseSnapCheckBox = new PsychUICheckBox(objX, objY, 'Mouse Scroll Snap', 100, function() chartEditorSave.data.mouseScrollSnap = mouseSnapCheckBox.checked);
		mouseSnapCheckBox.checked = chartEditorSave.data.mouseScrollSnap;

		ignoreProgressCheckBox = new PsychUICheckBox(objX + 150, objY, 'Ignore Progress Warnings', 100, function() chartEditorSave.data.ignoreProgressWarns = ignoreProgressCheckBox.checked);
		ignoreProgressCheckBox.checked = chartEditorSave.data.ignoreProgressWarns;

		objY += 50;
		hitsoundPlayerStepper = new PsychUINumericStepper(objX, objY, 0.2, 0, 0, 1, 1);
		hitsoundOpponentStepper = new PsychUINumericStepper(objX + 100, objY, 0.2, 0, 0, 1, 1);
		metronomeStepper = new PsychUINumericStepper(objX + 200, objY, 0.2, 0, 0, 1, 1);

		objY += 50;
		instVolumeStepper = new PsychUINumericStepper(objX, objY, 0.1, 0.6, 0, 1, 1);
		instVolumeStepper.onValueChange = updateAudioVolume;
		playerVolumeStepper = new PsychUINumericStepper(objX + 100, objY, 0.1, 1, 0, 1, 1);
		playerVolumeStepper.onValueChange = updateAudioVolume;
		opponentVolumeStepper = new PsychUINumericStepper(objX + 200, objY, 0.1, 1, 0, 1, 1);
		opponentVolumeStepper.onValueChange = updateAudioVolume;

		objY += 25;
		instMuteCheckBox = new PsychUICheckBox(objX, objY, 'Mute', 60, updateAudioVolume);
		playerMuteCheckBox = new PsychUICheckBox(objX + 100, objY, 'Mute', 60, updateAudioVolume);
		opponentMuteCheckBox = new PsychUICheckBox(objX + 200, objY, 'Mute', 60, updateAudioVolume);

		tab_group.add(playbackSlider);
		tab_group.add(mouseSnapCheckBox);
		tab_group.add(ignoreProgressCheckBox);

		tab_group.add(new FlxText(hitsoundPlayerStepper.x, hitsoundPlayerStepper.y - 15, 100, 'Hitsound (Player):'));
		tab_group.add(new FlxText(hitsoundOpponentStepper.x, hitsoundOpponentStepper.y - 15, 100, 'Hitsound (Opp.):'));
		tab_group.add(new FlxText(metronomeStepper.x, metronomeStepper.y - 15, 100, 'Metronome:'));
		tab_group.add(hitsoundPlayerStepper);
		tab_group.add(hitsoundOpponentStepper);
		tab_group.add(metronomeStepper);
		
		tab_group.add(new FlxText(instVolumeStepper.x, instVolumeStepper.y - 15, 100, 'Inst. Volume:'));
		tab_group.add(new FlxText(playerVolumeStepper.x, playerVolumeStepper.y - 15, 100, 'Main Vocals:'));
		tab_group.add(new FlxText(opponentVolumeStepper.x, opponentVolumeStepper.y - 15, 100, 'Opp. Vocals:'));
		tab_group.add(instVolumeStepper);
		tab_group.add(instMuteCheckBox);
		tab_group.add(playerVolumeStepper);
		tab_group.add(playerMuteCheckBox);
		tab_group.add(opponentVolumeStepper);
		tab_group.add(opponentMuteCheckBox);
	}

	var gameOverCharDropDown:PsychUIDropDownMenu;
	var gameOverSndInputText:PsychUIInputText;
	var gameOverLoopInputText:PsychUIInputText;
	var gameOverRetryInputText:PsychUIInputText;
	var noRGBCheckBox:PsychUICheckBox;
	static final SUSTAIN_MODE_LABELS:Array<String> = ['Sustain: Psych', 'Sustain: Stretched', 'Sustain: Tiled'];
	var sustainModeDropDown:PsychUIDropDownMenu;
	var noteTextureInputText:PsychUIInputText;
	var noteSplashesInputText:PsychUIInputText;
	function addDataTab()
	{
		var tab_group = mainBox.getTab('Data').menu;
		var objX = 10;
		var objY = 25;
		gameOverCharDropDown = new PsychUIDropDownMenu(objX, objY, [''], function(id:Int, character:String)
		{
			PlayState.SONG.gameOverChar = character;
			if(character.length < 1) Reflect.deleteField(PlayState.SONG, 'gameOverChar');
			trace('selected $character');
		});

		objY += 40;
		gameOverSndInputText = new PsychUIInputText(objX, objY, 120, '', 8);
		gameOverSndInputText.onChange = function(old:String, cur:String)
		{
			PlayState.SONG.gameOverSound = cur;
			if(cur.trim().length < 1) Reflect.deleteField(PlayState.SONG, 'gameOverSound');
		}
		objY += 40;
		gameOverLoopInputText = new PsychUIInputText(objX, objY, 120, '', 8);
		gameOverLoopInputText.onChange = function(old:String, cur:String)
		{
			PlayState.SONG.gameOverLoop = cur;
			if(cur.trim().length < 1) Reflect.deleteField(PlayState.SONG, 'gameOverLoop');
		}
		objY += 40;
		gameOverRetryInputText = new PsychUIInputText(objX, objY, 120, '', 8);
		gameOverRetryInputText.onChange = function(old:String, cur:String)
		{
			PlayState.SONG.gameOverEnd = cur;
			if(cur.trim().length < 1) Reflect.deleteField(PlayState.SONG, 'gameOverEnd');
		}

		objY += 35;
		noRGBCheckBox = new PsychUICheckBox(objX, objY, 'Disable Note RGB', 100, updateNotesRGB);
		sustainModeDropDown = new PsychUIDropDownMenu(objX + 140, objY, SUSTAIN_MODE_LABELS.copy(), function(id:Int, label:String)
		{
			var mode:Int = SUSTAIN_MODE_LABELS.indexOf(label);
			if (mode < 0) return;
			PlayState.SONG.sustainMode = mode;
			PlayState.SONG.vsliceSustains = (mode > 0);
		}, 120);
		
		objY += 40;
		noteTextureInputText = new PsychUIInputText(objX, objY, 120, '');
		noteTextureInputText.unfocus = function()
		{
			var changed:Bool = false;
			if(PlayState.SONG.arrowSkin != noteTextureInputText.text) changed = true;
			PlayState.SONG.arrowSkin = noteTextureInputText.text.trim();
			if(PlayState.SONG.arrowSkin.trim().length < 1) PlayState.SONG.arrowSkin = null;

			if(changed)
			{
				var textureLoad:String = 'images/${noteTextureInputText.text}.png';
				if(Paths.fileExists(textureLoad, IMAGE) || noteTextureInputText.text.trim() == '')
				{
					for (note in notes)
					{
						if(note == null) continue;
						note.reloadNote(note.texture);
		
						if(note.width > note.height)
							note.setGraphicSize(GRID_SIZE);
						else
							note.setGraphicSize(0, GRID_SIZE);
		
						note.updateHitbox();
					}
					if(noteTextureInputText.text.trim().length > 0) showOutput('Reloaded notes to: "$textureLoad"');
					else showOutput('Reloaded notes to default texture');
					
				}
				else showOutput('ERROR: "$textureLoad" not found.', true);
			}
		};

		noteSplashesInputText = new PsychUIInputText(objX + 140, objY, 120, '');
		noteSplashesInputText.onChange = function(old:String, cur:String)
		{
			PlayState.SONG.splashSkin = cur;
			if(cur.trim().length < 1) PlayState.SONG.splashSkin = null;
		}
	
		tab_group.add(new FlxText(gameOverCharDropDown.x, gameOverCharDropDown.y - 15, 120, 'Game Over Character:'));
		tab_group.add(new FlxText(gameOverSndInputText.x, gameOverSndInputText.y - 15, 180, 'Game Over Death Sound (sounds/):'));
		tab_group.add(new FlxText(gameOverLoopInputText.x, gameOverLoopInputText.y - 15, 180, 'Game Over Loop Music (music/):'));
		tab_group.add(new FlxText(gameOverRetryInputText.x, gameOverRetryInputText.y - 15, 180, 'Game Over Retry Music (music/):'));
		tab_group.add(gameOverSndInputText);
		tab_group.add(gameOverLoopInputText);
		tab_group.add(gameOverRetryInputText);
		tab_group.add(noRGBCheckBox);

		tab_group.add(new FlxText(noteTextureInputText.x, noteTextureInputText.y - 15, 100, 'Note Texture:'));
		tab_group.add(new FlxText(noteSplashesInputText.x, noteSplashesInputText.y - 15, 120, 'Note Splashes Texture:'));
		tab_group.add(noteTextureInputText);
		tab_group.add(noteSplashesInputText);
		tab_group.add(sustainModeDropDown);

		tab_group.add(gameOverCharDropDown); //lowest priority to display properly
	}

	static inline var EVENT_STACK_ROWS:Int = 4;

	var eventDropDown:PsychUIDropDownMenu;
	var value1InputText:PsychUIInputText;
	var value2InputText:PsychUIInputText;
	var selectedEventText:FlxText;
	var eventDescriptionText:FlxText;

	var eventStackButtons:Array<PsychUIButton> = [];
	var eventStackUpBtn:PsychUIButton;
	var eventStackDownBtn:PsychUIButton;
	var eventStackScroll:Int = 0;
	var copiedSubEvents:Array<Array<String>> = [];
	var _updatingEventUI:Bool = false;
	var _lastHighlightedEvent:EventMetaNote = null;

	var eventsList:Array<Array<String>>;
	var curEventSelected:Int = 0;

	function cloneSubEvents(src:Array<Array<String>>):Array<Array<String>>
	{
		var out:Array<Array<String>> = [];
		if(src == null) return out;
		for (ev in src)
		{
			if(ev == null) continue;
			out.push([
				ev[0] != null ? Std.string(ev[0]) : '',
				ev[1] != null ? Std.string(ev[1]) : '',
				ev[2] != null ? Std.string(ev[2]) : ''
			]);
		}
		return out;
	}

	function setEventSubEvents(ev:EventMetaNote, list:Array<Array<String>>):Void
	{
		ev.events = list;
		ev.songData[1] = list;
		ev.updateEventText();
	}

	function getSelectedEventNotes():Array<EventMetaNote>
	{
		var list:Array<EventMetaNote> = [];
		for (n in selectedNotes)
			if(n != null && n.isEvent)
				list.push(cast (n, EventMetaNote));
		return list;
	}

	function findEventAtTime(time:Float):EventMetaNote
	{
		var idx:Int = findEventIndex(time - 1.0);
		while(idx < events.length)
		{
			var ev:EventMetaNote = events[idx++];
			if(ev == null) continue;
			if(ev.strumTime > time + 1.0) break;
			if(Math.abs(ev.strumTime - time) < 1.0) return ev;
		}
		return null;
	}

	function recordEventEdit(items:Array<Dynamic>, ?removedEvents:Array<EventMetaNote> = null, ?coalesceKey:String = null):Void
	{
		if(items == null || items.length == 0) return;

		if(coalesceKey != null && currentUndo == 0 && undoActions.length > 0)
		{
			var top:UndoStruct = undoActions[0];
			if(top != null && top.action == EDIT_EVENT && top.data.coalesceKey == coalesceKey)
			{
				var topItems:Array<Dynamic> = top.data.items;
				if(topItems != null && topItems.length == items.length)
				{
					var same:Bool = true;
					for (i in 0...items.length)
						if(topItems[i].event != items[i].event) { same = false; break; }
					if(same)
					{
						for (i in 0...items.length)
							topItems[i].newEvents = items[i].newEvents;
						return;
					}
				}
			}
		}

		addUndoAction(EDIT_EVENT, {
			items: items,
			removedEvents: removedEvents,
			coalesceKey: coalesceKey
		});
	}

	function formatSubEventRow(idx:Int, ev:Array<String>, isActive:Bool):String
	{
		var name:String = (ev[0] != null && ev[0].length > 0) ? ev[0] : '(Empty)';
		var v1:String = (ev[1] != null) ? ev[1] : '';
		var v2:String = (ev[2] != null) ? ev[2] : '';
		var vals:String = '';
		if(v1.length > 0 && v2.length > 0) vals = ' [$v1 | $v2]';
		else if(v1.length > 0) vals = ' [$v1]';
		else if(v2.length > 0) vals = ' [| $v2]';
		var line:String = (isActive ? '> ' : '  ') + '${idx + 1}. $name$vals';
		if(line.length > 38) line = line.substr(0, 35) + '...';
		return line;
	}

	function refreshEventStackUI():Void
	{
		if(eventStackButtons.length == 0) return;

		var singleEv:EventMetaNote = (selectedNotes.length == 1 && selectedNotes[0].isEvent) ? cast (selectedNotes[0], EventMetaNote) : null;
		if(singleEv == null)
		{
			for (btn in eventStackButtons)
				btn.visible = btn.active = false;
			if(eventStackUpBtn != null) eventStackUpBtn.visible = eventStackUpBtn.active = false;
			if(eventStackDownBtn != null) eventStackDownBtn.visible = eventStackDownBtn.active = false;
			return;
		}

		var total:Int = singleEv.events.length;
		if(curEventSelected < eventStackScroll)
			eventStackScroll = curEventSelected;
		else if(curEventSelected >= eventStackScroll + EVENT_STACK_ROWS)
			eventStackScroll = curEventSelected - EVENT_STACK_ROWS + 1;

		var maxScroll:Int = total > EVENT_STACK_ROWS ? (total - EVENT_STACK_ROWS) : 0;
		eventStackScroll = Std.int(FlxMath.bound(eventStackScroll, 0, maxScroll));

		for (i in 0...EVENT_STACK_ROWS)
		{
			var btn:PsychUIButton = eventStackButtons[i];
			var idx:Int = eventStackScroll + i;
			if(idx < total)
			{
				var active:Bool = (idx == curEventSelected);
				btn.visible = btn.active = true;
				btn.text.text = formatSubEventRow(idx, singleEv.events[idx], active);
				btn.normalStyle.bgColor = active ? 0xFF2B6CB0 : 0xFF3A3A3A;
				btn.normalStyle.textColor = active ? FlxColor.WHITE : 0xFFE2E2E2;
			}
			else
				btn.visible = btn.active = false;
		}

		var needScroll:Bool = total > EVENT_STACK_ROWS;
		eventStackUpBtn.visible = eventStackUpBtn.active = needScroll;
		eventStackDownBtn.visible = eventStackDownBtn.active = needScroll;
	}

	function addSubEventToSelected():Void
	{
		if(selectedNotes.length == 1 && selectedNotes[0].isEvent)
		{
			var ev:EventMetaNote = cast (selectedNotes[0], EventMetaNote);
			var before = cloneSubEvents(ev.events);
			var evName:String = (eventsList != null && eventsList.length > 0) ? eventsList[Std.int(Math.max(eventDropDown.selectedIndex, 0))][0] : '';
			ev.events.push([evName, '', '']);
			setEventSubEvents(ev, ev.events);
			curEventSelected = ev.events.length - 1;
			recordEventEdit([{event: ev, oldEvents: before, newEvents: cloneSubEvents(ev.events)}]);
			updateSelectedEventText();
		}
		else if(!lockedEvents)
		{
			var secStart:Float = cachedSectionTimes[curSec];
			var step:Float = (cachedSectionCrochets[curSec] / 4) / (curQuant / 16);
			var targetTime:Float = secStart + Math.round((Conductor.songPosition - secStart) / step) * step;
			var evName:String = (eventsList != null && eventsList.length > 0) ? eventsList[Std.int(Math.max(eventDropDown.selectedIndex, 0))][0] : '';

			var existing:EventMetaNote = findEventAtTime(targetTime);
			if(existing != null)
			{
				var before = cloneSubEvents(existing.events);
				existing.events.push([evName, value1InputText.text, value2InputText.text]);
				setEventSubEvents(existing, existing.events);
				recordEventEdit([{event: existing, oldEvents: before, newEvents: cloneSubEvents(existing.events)}]);
				resetSelectedNotes();
				selectedNotes.push(existing);
				curEventSelected = existing.events.length - 1;
				onSelectNote();
			}
			else
			{
				var created:EventMetaNote = createEvent([targetTime, [[evName, value1InputText.text, value2InputText.text]]]);
				events.insert(findEventIndex(targetTime), created);
				resetSelectedNotes();
				selectedNotes.push(created);
				curEventSelected = 0;
				addUndoAction(ADD_NOTE, {events: [created]});
				onSelectNote();
				softReloadNotes();
			}
		}
	}

	function removeSelectedSubEvent():Void
	{
		if(selectedNotes.length != 1 || !selectedNotes[0].isEvent)
		{
			showOutput('Select a single event cell first!', true);
			return;
		}
		var ev:EventMetaNote = cast (selectedNotes[0], EventMetaNote);
		if(ev.events.length > 1)
		{
			var before = cloneSubEvents(ev.events);
			ev.events.splice(curEventSelected, 1);
			curEventSelected = Std.int(FlxMath.bound(curEventSelected, 0, ev.events.length - 1));
			setEventSubEvents(ev, ev.events);
			recordEventEdit([{event: ev, oldEvents: before, newEvents: cloneSubEvents(ev.events)}]);
			updateSelectedEventText();
		}
		else
		{
			selectedNotes.remove(ev);
			events.remove(ev);
			curRenderedNotes.remove(ev, true);
			addUndoAction(DELETE_NOTE, {events: [ev]});
			onSelectNote();
		}
	}

	function moveSelectedSubEvent(dir:Int):Void
	{
		if(selectedNotes.length != 1 || !selectedNotes[0].isEvent) return;
		var ev:EventMetaNote = cast (selectedNotes[0], EventMetaNote);
		if(ev.events.length < 2) return;

		var target:Int = curEventSelected + dir;
		if(target < 0 || target >= ev.events.length) return;

		var before = cloneSubEvents(ev.events);
		var tmp = ev.events[curEventSelected];
		ev.events[curEventSelected] = ev.events[target];
		ev.events[target] = tmp;
		curEventSelected = target;
		setEventSubEvents(ev, ev.events);
		recordEventEdit([{event: ev, oldEvents: before, newEvents: cloneSubEvents(ev.events)}]);
		updateSelectedEventText();
	}

	function duplicateSelectedSubEvent():Void
	{
		if(selectedNotes.length != 1 || !selectedNotes[0].isEvent)
		{
			showOutput('Select a single event cell first!', true);
			return;
		}
		var ev:EventMetaNote = cast (selectedNotes[0], EventMetaNote);
		if(ev.events.length < 1) return;

		var before = cloneSubEvents(ev.events);
		var src = ev.events[curEventSelected];
		var copy:Array<String> = [
			src[0] != null ? src[0] : '',
			src[1] != null ? src[1] : '',
			src[2] != null ? src[2] : ''
		];
		ev.events.insert(curEventSelected + 1, copy);
		curEventSelected++;
		setEventSubEvents(ev, ev.events);
		recordEventEdit([{event: ev, oldEvents: before, newEvents: cloneSubEvents(ev.events)}]);
		updateSelectedEventText();
		showOutput('Duplicated sub-event #${curEventSelected + 1}');
	}

	function copySelectedSubEvent(all:Bool):Void
	{
		if(selectedNotes.length != 1 || !selectedNotes[0].isEvent)
		{
			showOutput('Select a single event cell to copy!', true);
			return;
		}
		var ev:EventMetaNote = cast (selectedNotes[0], EventMetaNote);
		if(ev.events.length < 1) return;

		if(all)
		{
			copiedSubEvents = cloneSubEvents(ev.events);
			showOutput('Copied stack (${copiedSubEvents.length} events)');
		}
		else
		{
			var src = ev.events[curEventSelected];
			copiedSubEvents = [[
				src[0] != null ? src[0] : '',
				src[1] != null ? src[1] : '',
				src[2] != null ? src[2] : ''
			]];
			showOutput('Copied event: ${copiedSubEvents[0][0]}');
		}
	}

	function pasteSubEvents():Void
	{
		if(copiedSubEvents.length == 0)
		{
			showOutput('Copy an event first!', true);
			return;
		}
		var selEvs = getSelectedEventNotes();
		if(selEvs.length > 0)
		{
			var items:Array<Dynamic> = [];
			for (ev in selEvs)
			{
				var before = cloneSubEvents(ev.events);
				for (sub in copiedSubEvents)
					ev.events.push(sub.copy());
				setEventSubEvents(ev, ev.events);
				items.push({event: ev, oldEvents: before, newEvents: cloneSubEvents(ev.events)});
			}
			recordEventEdit(items);
			if(selEvs.length == 1)
				curEventSelected = selEvs[0].events.length - 1;
			updateSelectedEventText();
			showOutput('Pasted ${copiedSubEvents.length} sub-event(s) to ${selEvs.length} cell(s)');
		}
		else if(!lockedEvents)
		{
			var secStart:Float = cachedSectionTimes[curSec];
			var step:Float = (cachedSectionCrochets[curSec] / 4) / (curQuant / 16);
			var targetTime:Float = secStart + Math.round((Conductor.songPosition - secStart) / step) * step;

			var existing:EventMetaNote = findEventAtTime(targetTime);
			if(existing != null)
			{
				var before = cloneSubEvents(existing.events);
				for (sub in copiedSubEvents)
					existing.events.push(sub.copy());
				setEventSubEvents(existing, existing.events);
				recordEventEdit([{event: existing, oldEvents: before, newEvents: cloneSubEvents(existing.events)}]);
				resetSelectedNotes();
				selectedNotes.push(existing);
				curEventSelected = existing.events.length - 1;
				if(!uiHidden) mainBox.selectedName = 'Events';
				onSelectNote();
				showOutput('Added ${copiedSubEvents.length} sub-event(s) to cell');
			}
			else
			{
				var created:EventMetaNote = createEvent([targetTime, cloneSubEvents(copiedSubEvents)]);
				events.insert(findEventIndex(targetTime), created);
				resetSelectedNotes();
				selectedNotes.push(created);
				curEventSelected = created.events.length - 1;
				addUndoAction(ADD_NOTE, {events: [created]});
				if(!uiHidden) mainBox.selectedName = 'Events';
				onSelectNote();
				softReloadNotes();
				showOutput('Placed ${copiedSubEvents.length} event(s) at playhead');
			}
		}
	}

	function replaceSelectedSubEvent():Void
	{
		if(copiedSubEvents.length == 0)
		{
			showOutput('Copy an event first!', true);
			return;
		}
		var selEvs = getSelectedEventNotes();
		if(selEvs.length == 0)
		{
			showOutput('Select an event cell to replace!', true);
			return;
		}
		var items:Array<Dynamic> = [];
		for (ev in selEvs)
		{
			var before = cloneSubEvents(ev.events);
			if(copiedSubEvents.length > 1)
				ev.events = cloneSubEvents(copiedSubEvents);
			else
			{
				var idx:Int = (selEvs.length == 1) ? Std.int(FlxMath.bound(curEventSelected, 0, ev.events.length - 1)) : (ev.events.length - 1);
				ev.events[idx] = copiedSubEvents[0].copy();
			}
			setEventSubEvents(ev, ev.events);
			items.push({event: ev, oldEvents: before, newEvents: cloneSubEvents(ev.events)});
		}
		recordEventEdit(items);
		updateSelectedEventText();
		showOutput('Replaced event in ${selEvs.length} cell(s)');
	}

	function mergeSelectedEvents():Void
	{
		var selEvs = getSelectedEventNotes();
		if(selEvs.length == 1)
		{
			var t:Float = selEvs[0].strumTime;
			for (ev in events)
				if(ev != null && ev != selEvs[0] && Math.abs(ev.strumTime - t) < 1.0)
					selEvs.push(ev);
		}
		if(selEvs.length < 2)
		{
			showOutput('Select 2+ event cells to merge!', true);
			return;
		}

		selEvs.sort(PlayState.sortByTime);
		var target:EventMetaNote = selEvs[0];
		var before = cloneSubEvents(target.events);
		var removed:Array<EventMetaNote> = [];

		for (i in 1...selEvs.length)
		{
			var other:EventMetaNote = selEvs[i];
			for (sub in cloneSubEvents(other.events))
				target.events.push(sub);
			events.remove(other);
			selectedNotes.remove(other);
			curRenderedNotes.remove(other, true);
			removed.push(other);
		}

		setEventSubEvents(target, target.events);
		recordEventEdit([{event: target, oldEvents: before, newEvents: cloneSubEvents(target.events)}], removed);
		resetSelectedNotes();
		selectedNotes.push(target);
		curEventSelected = target.events.length - 1;
		onSelectNote();
		softReloadNotes();
		showOutput('Merged ${removed.length + 1} cells (${target.events.length} events)');
	}

	function addEventsTab()
	{
		var tab_group = mainBox.getTab('Events').menu;
		var objX = 10;
		var objY = 18;

		function changeEventsField(val:String, fieldIdx:Int, keyTag:String)
		{
			if(_updatingEventUI) return;
			var selEvs = getSelectedEventNotes();
			if(selEvs.length == 0) return;

			var items:Array<Dynamic> = [];
			for (ev in selEvs)
			{
				var before = cloneSubEvents(ev.events);
				var idx:Int = (selEvs.length == 1) ? Std.int(FlxMath.bound(curEventSelected, 0, ev.events.length - 1)) : (ev.events.length - 1);
				ev.events[idx][fieldIdx] = val;
				setEventSubEvents(ev, ev.events);
				items.push({event: ev, oldEvents: before, newEvents: cloneSubEvents(ev.events)});
			}
			recordEventEdit(items, null, keyTag + '_' + curEventSelected);
			refreshEventStackUI();
		}

		eventDropDown = new PsychUIDropDownMenu(objX, objY, [], function(id:Int, character:String)
		{
			var eventSelected:Array<String> = eventsList[id];
			if(eventSelected == null) return;
			var eventName:String = eventSelected[0];
			var description:String = eventSelected[1];
			eventDescriptionText.text = description != null ? description : '';
			changeEventsField(eventName, 0, 'name');
		}, 126);

		var addButton:PsychUIButton = new PsychUIButton(162, objY, '+', addSubEventToSelected, 22);
		addButton.normalStyle.bgColor = FlxColor.GREEN;
		addButton.normalStyle.textColor = FlxColor.WHITE;

		var removeButton:PsychUIButton = new PsychUIButton(187, objY, '-', removeSelectedSubEvent, 22);
		removeButton.normalStyle.bgColor = FlxColor.RED;
		removeButton.normalStyle.textColor = FlxColor.WHITE;

		var upButton:PsychUIButton = new PsychUIButton(212, objY, '^', function() moveSelectedSubEvent(-1), 20);
		var downButton:PsychUIButton = new PsychUIButton(235, objY, 'v', function() moveSelectedSubEvent(1), 20);
		var dupButton:PsychUIButton = new PsychUIButton(258, objY, 'Dup', duplicateSelectedSubEvent, 32);
		var mergeButton:PsychUIButton = new PsychUIButton(293, objY, 'Mrg', mergeSelectedEvents, 28);

		selectedEventText = new FlxText(objX, 46, 95, 'New Event');

		var copySubBtn:PsychUIButton = new PsychUIButton(106, 43, 'Copy', function() copySelectedSubEvent(false), 44);
		var copyAllBtn:PsychUIButton = new PsychUIButton(153, 43, 'CpAll', function() copySelectedSubEvent(true), 48);
		var pasteSubBtn:PsychUIButton = new PsychUIButton(204, 43, 'Paste+', pasteSubEvents, 56);
		var replaceSubBtn:PsychUIButton = new PsychUIButton(263, 43, 'Repl', replaceSelectedSubEvent, 58);

		eventStackButtons = [];
		for (i in 0...EVENT_STACK_ROWS)
		{
			var slotIdx:Int = i;
			var rowBtn:PsychUIButton = new PsychUIButton(objX, 68 + i * 19, '', function()
			{
				if(selectedNotes.length != 1 || !selectedNotes[0].isEvent) return;
				var ev:EventMetaNote = cast (selectedNotes[0], EventMetaNote);
				var targetIdx:Int = eventStackScroll + slotIdx;
				if(targetIdx >= 0 && targetIdx < ev.events.length)
				{
					curEventSelected = targetIdx;
					updateSelectedEventText();
				}
			}, 292);
			rowBtn.resize(292, 18);
			rowBtn.text.alignment = LEFT;
			rowBtn.visible = rowBtn.active = false;
			eventStackButtons.push(rowBtn);
			tab_group.add(rowBtn);
		}

		eventStackUpBtn = new PsychUIButton(304, 68, '^', function()
		{
			eventStackScroll = Std.int(Math.max(0, eventStackScroll - 1));
			refreshEventStackUI();
		}, 17);
		eventStackUpBtn.resize(17, 36);
		eventStackUpBtn.visible = eventStackUpBtn.active = false;

		eventStackDownBtn = new PsychUIButton(304, 106, 'v', function()
		{
			eventStackScroll++;
			refreshEventStackUI();
		}, 17);
		eventStackDownBtn.resize(17, 36);
		eventStackDownBtn.visible = eventStackDownBtn.active = false;

		value1InputText = new PsychUIInputText(objX, 163, 150, '', 8);
		value1InputText.onChange = function(old:String, cur:String) changeEventsField(cur, 1, 'v1');
		value2InputText = new PsychUIInputText(170, 163, 150, '', 8);
		value2InputText.onChange = function(old:String, cur:String) changeEventsField(cur, 2, 'v2');

		eventDescriptionText = new FlxText(objX, 188, 310, defaultEvents[0][1]);

		tab_group.add(new FlxText(objX, 4, 80, 'Event:'));
		tab_group.add(new FlxText(value1InputText.x, value1InputText.y - 14, 80, 'Value 1:'));
		tab_group.add(new FlxText(value2InputText.x, value2InputText.y - 14, 80, 'Value 2:'));

		tab_group.add(addButton);
		tab_group.add(removeButton);
		tab_group.add(upButton);
		tab_group.add(downButton);
		tab_group.add(dupButton);
		tab_group.add(mergeButton);
		tab_group.add(selectedEventText);
		tab_group.add(copySubBtn);
		tab_group.add(copyAllBtn);
		tab_group.add(pasteSubBtn);
		tab_group.add(replaceSubBtn);
		tab_group.add(eventStackUpBtn);
		tab_group.add(eventStackDownBtn);
		tab_group.add(value1InputText);
		tab_group.add(value2InputText);
		tab_group.add(eventDescriptionText);
		tab_group.add(eventDropDown);
	}

	var curLineSelected:Int = 0;
	var lineHeaderTxt:FlxText;
	var lineCharDropDown:PsychUIDropDownMenu;
	var lineTypeDropDown:PsychUIDropDownMenu;
	var lineVisibleCheck:PsychUICheckBox;
	var lineCpuCheck:PsychUICheckBox;
	var linePosXStepper:PsychUINumericStepper;
	var linePosYStepper:PsychUINumericStepper;
	var lineScaleStepper:PsychUINumericStepper;
	var lineSpeedStepper:PsychUINumericStepper;
	var lineVocalsInput:PsychUIInputText;
	var lineCamXStepper:PsychUINumericStepper;
	var lineCamYStepper:PsychUINumericStepper;
	var _updatingLineUI:Bool = false;

	function updateLinePos():Void
	{
		var line = ensureStrumLines()[curLineSelected];
		line.strumPos = [linePosXStepper.value, linePosYStepper.value];
	}

	function updateLineCamOffset():Void
	{
		var line = ensureStrumLines()[curLineSelected];
		var cx:Float = lineCamXStepper.value;
		var cy:Float = lineCamYStepper.value;
		line.cameraOffset = (cx == 0 && cy == 0) ? null : [cx, cy];
	}

	function addLinesTab()
	{
		var tab_group = mainBox.getTab('Lines').menu;
		var objX = 10;
		var objY = 10;

		var prevBtn:PsychUIButton = new PsychUIButton(objX, objY, '<', function()
		{
			var total:Int = (PlayState.SONG.strumLines != null) ? PlayState.SONG.strumLines.length : 2;
			curLineSelected = FlxMath.wrap(curLineSelected - 1, 0, total - 1);
			updateLineTabUI();
			focusLineInGrid(curLineSelected);
		}, 24);

		var nextBtn:PsychUIButton = new PsychUIButton(objX + 28, objY, '>', function()
		{
			var total:Int = (PlayState.SONG.strumLines != null) ? PlayState.SONG.strumLines.length : 2;
			curLineSelected = FlxMath.wrap(curLineSelected + 1, 0, total - 1);
			updateLineTabUI();
			focusLineInGrid(curLineSelected);
		}, 24);

		lineHeaderTxt = new FlxText(objX + 58, objY + 3, 185, 'Line 1 / 2');

		var addLineBtn:PsychUIButton = new PsychUIButton(objX + 250, objY, '+', function()
		{
			var list = ensureStrumLines();
			var defChar:String = (PlayState.SONG.gfVersion != null && PlayState.SONG.gfVersion.length > 0) ? PlayState.SONG.gfVersion : 'gf';
			list.push({
				characters: [defChar],
				type: 2,
				visible: true,
				strumScale: 1
			});
			curLineSelected = list.length - 1;
			syncGridPlayers();
			updateJsonData();
			rebuildGridLayout();
			updateLineTabUI();
			focusLineInGrid(curLineSelected);
			showOutput('Added StrumLine #${curLineSelected + 1}');
		}, 24);
		addLineBtn.normalStyle.bgColor = FlxColor.GREEN;
		addLineBtn.normalStyle.textColor = FlxColor.WHITE;

		var delLineBtn:PsychUIButton = new PsychUIButton(objX + 280, objY, '-', function()
		{
			if(PlayState.SONG.strumLines == null || curLineSelected < 2)
			{
				showOutput('Cannot delete default Opponent/Player lines!', true);
				return;
			}

			var delID:Int = curLineSelected;
			var minCol:Int = delID * GRID_COLUMNS_PER_PLAYER;
			var maxCol:Int = minCol + GRID_COLUMNS_PER_PLAYER;

			var i:Int = notes.length - 1;
			while(i >= 0)
			{
				var n = notes[i];
				if(n != null)
				{
					var d:Int = Std.int(n.songData[1]);
					if(d >= minCol && d < maxCol)
					{
						selectedNotes.remove(n);
						notes.remove(n);
						n.destroy();
					}
					else if(d >= maxCol)
						n.changeNoteData(d - GRID_COLUMNS_PER_PLAYER);
				}
				i--;
			}

			for (sec in PlayState.SONG.notes)
			{
			    if(sec != null && sec.cameraTarget != null)
			    {
			        if(sec.cameraTarget == delID) Reflect.deleteField(sec, 'cameraTarget');
			        else if(sec.cameraTarget > delID) sec.cameraTarget--;
			    }
			}
			PlayState.SONG.strumLines.splice(delID, 1);
			if(curLineSelected >= PlayState.SONG.strumLines.length)
				curLineSelected = PlayState.SONG.strumLines.length - 1;

			undoActions = [];
			currentUndo = 0;

			syncGridPlayers();
			updateJsonData();
			rebuildGridLayout();
			updateLineTabUI();
			showOutput('Removed StrumLine #${delID + 1}');
		}, 24);
		delLineBtn.normalStyle.bgColor = FlxColor.RED;
		delLineBtn.normalStyle.textColor = FlxColor.WHITE;

		objY += 42;
		lineCharDropDown = new PsychUIDropDownMenu(objX, objY, [''], function(id:Int, character:String)
		{
			if(_updatingLineUI) return;
			var line = ensureStrumLines()[curLineSelected];
			line.characters = [character];
			if(curLineSelected == 0)
			{
				PlayState.SONG.player2 = character;
				opponentDropDown.selectedLabel = character;
			}
			else if(curLineSelected == 1)
			{
				PlayState.SONG.player1 = character;
				playerDropDown.selectedLabel = character;
			}
			updateJsonData();
			updateHeads(true);
		}, 140);

		lineTypeDropDown = new PsychUIDropDownMenu(objX + 160, objY, ['Opponent', 'Player', 'Additional'], function(id:Int, label:String)
		{
			if(_updatingLineUI) return;
			var line = ensureStrumLines()[curLineSelected];
			line.type = id;
			line.cpuControlled = (id != 1);

			var gridIdx:Int = (curLineSelected == 1) ? 0 : (curLineSelected == 0 ? 1 : curLineSelected);
			var colStart:Int = gridIdx * GRID_COLUMNS_PER_PLAYER;
			var colEnd:Int = colStart + GRID_COLUMNS_PER_PLAYER;
			var isPlayerLine:Bool = (id == 1);
			for (n in notes)
			{
				if (n != null)
				{
					var d:Int = Std.int(n.songData[1]);
					if (d >= colStart && d < colEnd)
						n.mustPress = isPlayerLine;
				}
			}

			updateLineTabUI();
		}, 140);

		objY += 34;
		lineVisibleCheck = new PsychUICheckBox(objX, objY, 'Visible', 60, function()
		{
			if(_updatingLineUI) return;
			ensureStrumLines()[curLineSelected].visible = lineVisibleCheck.checked;
		});

		lineCpuCheck = new PsychUICheckBox(objX + 75, objY, 'CPU', 55, function()
		{
			if(_updatingLineUI) return;
			ensureStrumLines()[curLineSelected].cpuControlled = lineCpuCheck.checked;
		});

		lineVocalsInput = new PsychUIInputText(objX + 160, objY, 140, '', 8);
		lineVocalsInput.unfocus = function()
		{
			if(_updatingLineUI) return;
			var line = ensureStrumLines()[curLineSelected];
			var txt:String = lineVocalsInput.text.trim();
			line.vocalsSuffix = (txt.length > 0) ? txt : null;
			loadMusic();
			updateWaveform();
		};

		objY += 38;
		linePosXStepper = new PsychUINumericStepper(objX, objY, 0.05, 0.5, Math.NEGATIVE_INFINITY, Math.POSITIVE_INFINITY, 2, 65);
		linePosXStepper.onValueChange = function() { if(!_updatingLineUI) updateLinePos(); };

		linePosYStepper = new PsychUINumericStepper(objX + 78, objY, 10, 50, Math.NEGATIVE_INFINITY, Math.POSITIVE_INFINITY, 0, 65);
		linePosYStepper.onValueChange = function() { if(!_updatingLineUI) updateLinePos(); };

		lineCamXStepper = new PsychUINumericStepper(objX + 160, objY, 10, 0, -2000, 2000, 0, 65);
		lineCamXStepper.onValueChange = function() { if(!_updatingLineUI) updateLineCamOffset(); };

		lineCamYStepper = new PsychUINumericStepper(objX + 238, objY, 10, 0, -2000, 2000, 0, 65);
		lineCamYStepper.onValueChange = function() { if(!_updatingLineUI) updateLineCamOffset(); };

		objY += 38;
		lineScaleStepper = new PsychUINumericStepper(objX, objY, 0.05, 1, 0.2, 2.0, 2, 85);
		lineScaleStepper.onValueChange = function()
		{
			if(_updatingLineUI) return;
			ensureStrumLines()[curLineSelected].strumScale = lineScaleStepper.value;
		};

		lineSpeedStepper = new PsychUINumericStepper(objX + 160, objY, 0.1, 0, 0, 10, 2, 85);
		lineSpeedStepper.onValueChange = function()
		{
			if(_updatingLineUI) return;
			var line = ensureStrumLines()[curLineSelected];
			line.scrollSpeed = (lineSpeedStepper.value > 0) ? lineSpeedStepper.value : null;
		};

		objY += 34;
		var autoLayoutBtn = new PsychUIButton(objX, objY, 'Auto Layout', function()
		{
			var list = ensureStrumLines();
			var vis = [for (l in list) if(l.visible != false) l];
			if(vis.length < 1) return;

			var autoScale = vis.length > 2 ? FlxMath.roundDecimal(Math.min(1.0, 2.4 / vis.length), 2) : 1.0;
			var step = 1.0 / (vis.length + 1);
			for (i in 0...vis.length)
			{
				var oldY = (vis[i].strumPos != null && vis[i].strumPos.length > 1) ? vis[i].strumPos[1] : 50;
				vis[i].strumPos = [FlxMath.roundDecimal(step * (i + 1), 2), oldY];
				vis[i].strumScale = autoScale;
			}
			updateLineTabUI();
			showOutput('Auto-positioned ${vis.length} visible lines (scale $autoScale)');
		}, 140);

		var resetBtn:PsychUIButton = new PsychUIButton(objX + 160, objY, 'Reset Line', function()
		{
			if(PlayState.SONG.strumLines == null) return;
			var line = PlayState.SONG.strumLines[curLineSelected];
			line.strumPos = null;
			line.cameraOffset = null;
			line.vocalsSuffix = null;
			line.strumScale = 1;
			line.scrollSpeed = null;
			updateLineTabUI();
			loadMusic();
			updateWaveform();
		}, 140);

		tab_group.add(prevBtn);
		tab_group.add(nextBtn);
		tab_group.add(lineHeaderTxt);
		tab_group.add(addLineBtn);
		tab_group.add(delLineBtn);

		tab_group.add(lineVisibleCheck);
		tab_group.add(lineCpuCheck);
		tab_group.add(new FlxText(lineVocalsInput.x, lineVocalsInput.y - 14, 140, 'Voices Suffix (empty=Auto):'));
		tab_group.add(lineVocalsInput);

		tab_group.add(new FlxText(linePosXStepper.x, linePosXStepper.y - 14, 72, 'Pos X:'));
		tab_group.add(new FlxText(linePosYStepper.x, linePosYStepper.y - 14, 72, 'Pos Y:'));
		tab_group.add(new FlxText(lineCamXStepper.x, lineCamXStepper.y - 14, 72, 'Cam X:'));
		tab_group.add(new FlxText(lineCamYStepper.x, lineCamYStepper.y - 14, 72, 'Cam Y:'));
		tab_group.add(linePosXStepper);
		tab_group.add(linePosYStepper);
		tab_group.add(lineCamXStepper);
		tab_group.add(lineCamYStepper);

		tab_group.add(new FlxText(lineScaleStepper.x, lineScaleStepper.y - 14, 145, 'Scale:'));
		tab_group.add(new FlxText(lineSpeedStepper.x, lineSpeedStepper.y - 14, 145, 'Speed (0 = Def):'));
		tab_group.add(lineScaleStepper);
		tab_group.add(lineSpeedStepper);

		tab_group.add(autoLayoutBtn);
		tab_group.add(resetBtn);

		tab_group.add(new FlxText(lineCharDropDown.x, lineCharDropDown.y - 14, 140, 'Character:'));
		tab_group.add(new FlxText(lineTypeDropDown.x, lineTypeDropDown.y - 14, 140, 'Line Type:'));
		tab_group.add(lineCharDropDown);
		tab_group.add(lineTypeDropDown);
	}

	function updateLineTabUI():Void
	{
		if(lineHeaderTxt == null || PlayState.SONG == null) return;
		_updatingLineUI = true;

		var list:Array<StrumLineData> = (PlayState.SONG.strumLines != null && PlayState.SONG.strumLines.length >= 2)
			? PlayState.SONG.strumLines
			: [
				{characters: [PlayState.SONG.player2], type: 0, visible: true, strumScale: 1},
				{characters: [PlayState.SONG.player1], type: 1, visible: true, strumScale: 1}
			];

		curLineSelected = Std.int(FlxMath.bound(curLineSelected, 0, list.length - 1));
		var line:StrumLineData = list[curLineSelected];
		var typeNames:Array<String> = ['Opponent', 'Player', 'Additional'];
		var tIdx:Int = Std.int(FlxMath.bound(line.type, 0, 2));

		lineHeaderTxt.text = 'Line ${curLineSelected + 1} / ${list.length} (${typeNames[tIdx]})';
		lineCharDropDown.selectedLabel = (line.characters != null && line.characters.length > 0) ? line.characters[0] : '';
		lineTypeDropDown.selectedIndex = tIdx;
		lineVisibleCheck.checked = (line.visible != null) ? line.visible : (line.type != 2);
		lineCpuCheck.checked = (line.cpuControlled != null) ? line.cpuControlled : (line.type != 1);
		var defX = curLineSelected == 0 ? 0.25 : (curLineSelected == 1 ? 0.75 : 0.5);
		linePosXStepper.value = (line.strumPos != null && line.strumPos.length > 0) ? line.strumPos[0] : defX;
		linePosYStepper.value = (line.strumPos != null && line.strumPos.length > 1) ? line.strumPos[1] : 50;
		lineScaleStepper.value = (line.strumScale != null) ? line.strumScale : 1;
		lineSpeedStepper.value = (line.scrollSpeed != null) ? line.scrollSpeed : 0;

		lineVocalsInput.text = (line.vocalsSuffix != null) ? line.vocalsSuffix : '';
		lineCamXStepper.value = (line.cameraOffset != null && line.cameraOffset.length > 0) ? line.cameraOffset[0] : 0;
		lineCamYStepper.value = (line.cameraOffset != null && line.cameraOffset.length > 1) ? line.cameraOffset[1] : 0;
		updateCamTargetList();
		_updatingLineUI = false;
	}

	var susLengthLastVal:Float = 0; //used for multiple notes selected
	var susLengthStepper:PsychUINumericStepper;
	var strumTimeStepper:PsychUINumericStepper;
	var noteTypeDropDown:PsychUIDropDownMenu;
	var noteTypes:Array<String>;
	function addNoteTab()
	{
		var tab_group = mainBox.getTab('Note').menu;
		var objX = 10;
		var objY = 25;

		susLengthStepper = new PsychUINumericStepper(objX, objY, Conductor.stepCrochet / 2, 0, 0, Conductor.stepCrochet * 128, 1, 80);
		susLengthStepper.onValueChange = function()
		{
			var halfStep:Float = (Conductor.stepCrochet / 2);
			trace(halfStep, susLengthStepper.value);
			var val:Float = Math.round(susLengthStepper.value / halfStep) * halfStep;
			susLengthStepper.value = val;
			if(susLengthLastVal != susLengthStepper.value)
			{
				if(selectedNotes.length > 1)
				{
					for (note in selectedNotes)
					{
						if(note == null || note.isEvent) continue;
						note.setSustainLength(note.sustainLength + (susLengthStepper.value - susLengthLastVal), Conductor.stepCrochet, curZoom);
					}
				}
				else if(selectedNotes.length == 1) selectedNotes[0].setSustainLength(susLengthStepper.value, Conductor.stepCrochet, curZoom);
				susLengthLastVal = susLengthStepper.value;
			}
		};

		objY += 40;
		strumTimeStepper = new PsychUINumericStepper(objX, objY, Conductor.stepCrochet, 0, -5000, Math.POSITIVE_INFINITY, 3, 120);
		strumTimeStepper.onValueChange = function()
		{
			if(selectedNotes.length < 1) return;

			var firstTime:Float = selectedNotes[0].strumTime;
			for (note in selectedNotes)
			{
				if(note == null) continue;

				note.setStrumTime(Math.max(-5000, strumTimeStepper.value + (note.strumTime - firstTime)));
				positionNoteYOnTime(note, curSec);

				if(note.isEvent)
				{
					cast (note, EventMetaNote).updateEventText();
				}
			}
			softReloadNotes();
		};
		
		objY += 40;
		noteTypeDropDown = new PsychUIDropDownMenu(objX, objY, [], function(id:Int, changeToType:String)
		{
			var newSelected:Array<MetaNote> = [];
			var typeSelected:String = noteTypes[id].trim();
			for (note in selectedNotes)
			{
				if(note == null || note.isEvent) continue;

				if(typeSelected != null && typeSelected.length > 0)
					note.songData[3] = typeSelected;
				else
					note.songData.remove(note.songData[3]);

				var id:Int = notes.indexOf(note);
				if(id > -1)
				{
					notes[id] = createNote(note.songData, curSec);
					actionReplaceNotes(note, notes[id]);
					newSelected.push(notes[id]);
					note.destroy();
				}
			}
			selectedNotes = newSelected;
			softReloadNotes();
		}, 150);
		
		tab_group.add(new FlxText(susLengthStepper.x, susLengthStepper.y - 15, 80, 'Sustain length:'));
		tab_group.add(new FlxText(strumTimeStepper.x, strumTimeStepper.y - 15, 100, 'Note Hit time (ms):'));
		tab_group.add(new FlxText(noteTypeDropDown.x, noteTypeDropDown.y - 15, 80, 'Note Type:'));
		tab_group.add(susLengthStepper);
		tab_group.add(strumTimeStepper);
		tab_group.add(noteTypeDropDown);
	}

	var mustHitCheckBox:PsychUICheckBox;
	var gfSectionCheckBox:PsychUICheckBox;
	var altAnimSectionCheckBox:PsychUICheckBox;

	var changeBpmCheckBox:PsychUICheckBox;
	var changeBpmStepper:PsychUINumericStepper;
	var beatsPerSecStepper:PsychUINumericStepper;
	var camTargetDropDown:PsychUIDropDownMenu;

	function addSectionTab()
	{
		var affectNotes:PsychUICheckBox = null;
		var affectEvents:PsychUICheckBox = null;
		var copyLastSecStepper:PsychUINumericStepper = null;
		var tab_group = mainBox.getTab('Section').menu;
		var objX = 10;
		var objY = 10;
		function copyNotesOnSection(?secOff:Int = 0, ?showMessage:Bool = true) //Used on "Copy Section" and "Copy Last Section" buttons
		{
			var curSectionTime:Null<Float> = cachedSectionTimes[curSec - secOff];
			if(curSectionTime == null)
			{
				//showOutput('ERROR: Unknown section??', true);
				return;
			}

			var nextSectionTime:Null<Float> = cachedSectionTimes[curSec - secOff + 1];
			if(nextSectionTime == null) nextSectionTime = Math.POSITIVE_INFINITY;

			var notesCopyNum:Int = 0;
			if(affectNotes.checked)
			{
				copiedNotes = [];
				for (note in notes)
				{
					if(note.strumTime >= curSectionTime && note.strumTime < nextSectionTime)
					{
						var dataCopy:Array<Dynamic> = makeNoteDataCopy(note.songData, false);
						dataCopy[0] = note.strumTime - curSectionTime;
						copiedNotes.push(dataCopy);
						notesCopyNum++;
					}
				}
			}

			var eventsCopyNum:Int = 0;
			if(affectEvents.checked)
			{
				copiedEvents = [];
				for (event in events)
				{
					if(event.strumTime >= curSectionTime && event.strumTime < nextSectionTime)
					{
						var dataCopy:Array<Dynamic> = makeNoteDataCopy(event.songData, true);
						dataCopy[0] = event.strumTime - curSectionTime;
						copiedEvents.push(dataCopy);
						eventsCopyNum++;
					}
				}
			}

			if(showMessage)
			{
				if(notesCopyNum == 0 && eventsCopyNum == 0)
				{
					showOutput('Nothing to copy!', true);
					return;
				}

				var str:String = '';
				if(notesCopyNum > 0) str += 'Notes Copied: $notesCopyNum';
				if(eventsCopyNum > 0)
				{
					if(str.length > 0) str += '\n';
					str += 'Events Copied: $eventsCopyNum';
				}
	
				if(str.length > 0) showOutput(str);
			}
		}

		mustHitCheckBox = new PsychUICheckBox(objX, objY, 'Must Hit Sec.', 70, function()
		{
			var sec = getCurChartSection();
			if(sec != null) sec.mustHitSection = mustHitCheckBox.checked;
			updateHeads(true);
		});
		gfSectionCheckBox = new PsychUICheckBox(objX + 100, objY, 'GF Section', 70, function()
		{
			var sec = getCurChartSection();
			if(sec != null) sec.gfSection = gfSectionCheckBox.checked;
			updateHeads(true);
		});
		altAnimSectionCheckBox = new PsychUICheckBox(objX + 200, objY, 'Alt Anim', 70, function()
		{
			var sec = getCurChartSection();
			if(sec != null) sec.altAnim = altAnimSectionCheckBox.checked;
		});

		objY += 40;
		changeBpmCheckBox = new PsychUICheckBox(objX, objY, 'Change BPM', 80, function()
		{
			var sec = getCurChartSection();
			if(sec != null)
			{
				var oldTimes:Array<Float> = cachedSectionTimes.copy();
				sec.changeBPM = changeBpmCheckBox.checked;
				if(!Reflect.hasField(sec, 'bpm')) sec.bpm = changeBpmStepper.value;
				adaptNotesToNewTimes(oldTimes);
			}
		});

		objY += 25;
		changeBpmStepper = new PsychUINumericStepper(objX, objY, 1, 0, 1, 400, 3);
		changeBpmStepper.onValueChange = function()
		{
			var sec = getCurChartSection();
			if(sec != null)
			{
				var oldTimes:Array<Float> = cachedSectionTimes.copy();
				sec.bpm = changeBpmStepper.value;
				sec.changeBPM = true;
				changeBpmCheckBox.checked = true;
				adaptNotesToNewTimes(oldTimes);
			}
		};

		beatsPerSecStepper = new PsychUINumericStepper(objX + 150, objY, 1, 4, 1, 16, 2);
		beatsPerSecStepper.onValueChange = function()
		{
			beatsPerSecStepper.value = Math.round(beatsPerSecStepper.value * 4) / 4;
			var sec = getCurChartSection();
			if(sec != null)
			{
				var oldTimes:Array<Float> = cachedSectionTimes.copy();
				sec.sectionBeats = beatsPerSecStepper.value;
				adaptNotesToNewTimes(oldTimes);
			}
		};

		objY += 40;
		var copyButton:PsychUIButton = new PsychUIButton(objX, objY, 'Copy Section', copyNotesOnSection.bind());
		var pasteButton:PsychUIButton = new PsychUIButton(objX + 100, objY, 'Paste Section', function()
		{
			pasteCopiedNotesToSection(affectNotes.checked, affectEvents.checked);
		});
		var clearButton:PsychUIButton = new PsychUIButton(objX + 200, objY, 'Clear', function()
		{
			for (note in curRenderedNotes)
			{
				if(note == null) continue;

				if(!note.isEvent && affectNotes.checked)
					notes.remove(note);
				if(note.isEvent && affectEvents.checked)
					events.remove(cast (note, EventMetaNote));

				selectedNotes.remove(note);
			}
			softReloadNotes(true);
		});
		clearButton.normalStyle.bgColor = FlxColor.RED;
		clearButton.normalStyle.textColor = FlxColor.WHITE;

		objY += 25;
		affectNotes = new PsychUICheckBox(objX, objY, 'Notes', 60);
		affectNotes.checked = true;
		affectEvents = new PsychUICheckBox(objX + 100, objY, 'Events', 60);

		objY += 32;
		var copyLastSecButton:PsychUIButton = new PsychUIButton(objX, objY, 'Copy Last Section', function()
		{
			var lastCopiedNotes = copiedNotes;
			var lastCopiedEvents = copiedEvents;
			copyNotesOnSection(Std.int(copyLastSecStepper.value), false);
			pasteCopiedNotesToSection(affectNotes.checked, affectEvents.checked);
			copiedNotes = lastCopiedNotes;
			copiedEvents = lastCopiedEvents;
		});
		copyLastSecButton.resize(80, 26);
		copyLastSecStepper = new PsychUINumericStepper(objX + 110, objY + 2, 1, 1, -999, 999, 0);
		
		objY += 40;
		var swapSectionButton:PsychUIButton = new PsychUIButton(objX, objY, 'Swap Section', function()
		{
			var maxData:Int = GRID_COLUMNS_PER_PLAYER * GRID_PLAYERS;
			for (note in curRenderedNotes)
			{
				if(note != null && !note.isEvent)
				{
					var data:Int = note.songData[1] + GRID_COLUMNS_PER_PLAYER;
					if(data >= maxData) data -= maxData;
					note.changeNoteData(data);
					positionNoteXByData(note);
				}
			}
			softReloadNotes(true);
		});
		var duetSectionButton:PsychUIButton = new PsychUIButton(objX + 100, objY, 'Duet Section', function()
		{
			var side:Int = -1;
			for (note in curRenderedNotes.members)
			{
				if(note == null || note.isEvent) continue;

				//First figure out if there are notes on more than one player's sides to cancel operation early
				if(side > -1)
				{
					if(Math.floor(note.songData[1] / GRID_COLUMNS_PER_PLAYER) != side)
					{
						showOutput('You cannot press this button with notes on more than one side.');
						return;
					}
				}
				else side = Math.floor(note.songData[1] / GRID_COLUMNS_PER_PLAYER);
			}

			var pushedNotes:Array<MetaNote> = [];
			for (note in curRenderedNotes.members)
			{
				if(note == null || note.isEvent) continue;

				for (i in 0...GRID_PLAYERS)
				{
					if(i == side) continue;

					var songDataCopy:Array<Dynamic> = note.songData.copy();
					songDataCopy[1] = note.noteData + i * GRID_COLUMNS_PER_PLAYER;
					var newNote = createNote(songDataCopy);
					notes.push(newNote);
					pushedNotes.push(newNote);
				}
			}
			notes.sort(PlayState.sortByTime);
			softReloadNotes(true);
			
			addUndoAction(ADD_NOTE, {notes: pushedNotes});
		});
		var mirrorNotesButton:PsychUIButton = new PsychUIButton(objX + 200, objY, 'Mirror Notes', function()
		{
			var maxData:Int = GRID_COLUMNS_PER_PLAYER * GRID_PLAYERS;
			for (note in curRenderedNotes)
			{
				if(note == null || note.isEvent) continue;

				var data:Int = Std.int(note.songData[1]);
				note.changeNoteData((Math.floor(data / GRID_COLUMNS_PER_PLAYER) * GRID_COLUMNS_PER_PLAYER) + GRID_COLUMNS_PER_PLAYER - note.noteData - 1);
				positionNoteXByData(note);
			}
			softReloadNotes(true);
		});

		camTargetDropDown = new PsychUIDropDownMenu(objX + 185, copyLastSecStepper.y, ['Auto'], function(id:Int, label:String)
		{
			var sec = getCurChartSection();
			if(sec == null) return;
			if(id <= 0)
				Reflect.deleteField(sec, 'cameraTarget');
			else
			{
				sec.cameraTarget = id - 1;
				if(sec.cameraTarget == 0 || sec.cameraTarget == 1)
				{
					sec.mustHitSection = (sec.cameraTarget == 1);
					mustHitCheckBox.checked = sec.mustHitSection;
				}
			}
			updateHeads(true);
		}, 120);

		tab_group.add(mustHitCheckBox);
		tab_group.add(gfSectionCheckBox);
		tab_group.add(altAnimSectionCheckBox);

		tab_group.add(new FlxText(beatsPerSecStepper.x, beatsPerSecStepper.y - 15, 100, 'Beats per Section:'));
		tab_group.add(changeBpmCheckBox);
		tab_group.add(changeBpmStepper);
		tab_group.add(beatsPerSecStepper);
		
		tab_group.add(copyButton);
		tab_group.add(pasteButton);
		tab_group.add(clearButton);
		tab_group.add(affectNotes);
		tab_group.add(affectEvents);

		tab_group.add(copyLastSecButton);
		tab_group.add(copyLastSecStepper);

		tab_group.add(swapSectionButton);
		tab_group.add(duetSectionButton);
		tab_group.add(mirrorNotesButton);

		tab_group.add(new FlxText(camTargetDropDown.x, camTargetDropDown.y - 15, 120, 'Cam Target:'));
		tab_group.add(camTargetDropDown);
	}

	function reloadNotesDropdowns()
	{
		// Event drop down
		if(eventDropDown != null)
		{
			eventsList = [];
			var eventFiles:Array<String> = loadFileList('custom_events/', ['.txt']);
			for (file in eventFiles)
			{
				var desc:String = Paths.getTextFromFile('custom_events/$file.txt');
				eventsList.push([file, desc]);
			}

			for (id => event in defaultEvents)
				if(!eventsList.contains(event))
					eventsList.insert(id, event);
			
			var displayEventsList:Array<String> = [];
			for (id => data in eventsList)
			{
				if(id > 0)
					displayEventsList[id] = '$id. ${data[0]}';
				else
					displayEventsList.push('');
			}

			var lastSelected:String = eventDropDown.selectedLabel;
			eventDropDown.list = displayEventsList;
			eventDropDown.selectedLabel = lastSelected;
		}

		// Note type drop down
		if(noteTypeDropDown != null)
		{
			var exts:Array<String> = ['.txt'];
			#if LUA_ALLOWED exts.push('.lua'); #end
			#if HSCRIPT_ALLOWED exts.push('.hx'); #end
			noteTypes = loadFileList('custom_notetypes/', exts);
			for (id => noteType in Note.defaultNoteTypes)
				if(!noteTypes.contains(noteType))
					noteTypes.insert(id, noteType);

			if(Song.chartPath != null && Song.chartPath.length > 0)
			{
				var parentFolder:String = Song.chartPath.replace('\\', '/');
				parentFolder = parentFolder.substr(0, Song.chartPath.lastIndexOf('/')+1);
				var notetypeFile:Array<String> = CoolUtil.coolTextFile(parentFolder + 'notetypes.txt');
				if(notetypeFile.length > 0)
				{
					for (ntTyp in notetypeFile)
					{
						var name:String = ntTyp.trim();
						if(!noteTypes.contains(name))
							noteTypes.push(name);
					}
				}
			}
			
			var displayNoteTypes:Array<String> = noteTypes.copy();
			for (id => key in displayNoteTypes)
			{
				if(id == 0) continue;
				displayNoteTypes[id] = '$id. $key';
			}
			
			var lastSelected:String = noteTypeDropDown.selectedLabel;
			noteTypeDropDown.list = displayNoteTypes;
			noteTypeDropDown.selectedLabel = lastSelected;
		}
	}

	function pasteCopiedNotesToSection(?canCopyNotes:Bool = true, ?canCopyEvents:Bool = true, ?showMessage:Bool = true) //Used on "Paste Section" and "Copy Last Section" buttons
	{
		var curSectionTime:Null<Float> = cachedSectionTimes[curSec];
		if(curSectionTime == null)
		{
			showOutput('ERROR: Unknown section??', true);
			return [];
		}

		var pushedNotes:Array<MetaNote> = [];
		var nts:Array<MetaNote> = [];
		var evs:Array<EventMetaNote> = [];
		if(canCopyNotes && copiedNotes.length > 0)
		{
			for (note in copiedNotes)
			{
				if(note == null) continue;
				var dataCopy:Array<Dynamic> = makeNoteDataCopy(note, false);
				dataCopy[0] += curSectionTime;

				var createdNote = createNote(dataCopy, curSec);
				notes.push(createdNote);
				pushedNotes.push(createdNote);
				nts.push(createdNote);
			}
			notes.sort(PlayState.sortByTime);
		}

		if(canCopyEvents && copiedEvents.length > 0)
		{
			for (event in copiedEvents)
			{
				if(event == null) continue;
				var dataCopy:Array<Dynamic> = makeNoteDataCopy(event, true);
				dataCopy[0] += curSectionTime;

				var createdEvent = createEvent(dataCopy);
				events.push(createdEvent);
				pushedNotes.push(createdEvent);
				evs.push(createdEvent);
			}
			events.sort(PlayState.sortByTime);
		}
		loadSection();
		
		if(showMessage)
		{
			if(nts.length == 0 && evs.length == 0)
			{
				showOutput('Nothing to paste!', true);
				return [];
			}

			var str:String = '';
			if(nts.length > 0) str += 'Notes Added: ${nts.length}';
			if(evs.length > 0)
			{
				if(str.length > 0) str += '\n';
				str += 'Events Added: ${evs.length}';
			}

			if(str.length > 0) showOutput(str);
		}
		addUndoAction(ADD_NOTE, {notes: nts, events: evs});
		return pushedNotes;
	}

	var songNameInputText:PsychUIInputText;
	var allowVocalsCheckBox:PsychUICheckBox;

	var bpmStepper:PsychUINumericStepper;
	var scrollSpeedStepper:PsychUINumericStepper;
	var audioOffsetStepper:PsychUINumericStepper;

	var stageDropDown:PsychUIDropDownMenu;
	var playerDropDown:PsychUIDropDownMenu;
	var opponentDropDown:PsychUIDropDownMenu;
	var girlfriendDropDown:PsychUIDropDownMenu;
	
	function addSongTab()
	{
		var tab_group = mainBox.getTab('Song').menu;
		var objX = 10;
		var objY = 25;

		songNameInputText = new PsychUIInputText(objX, objY, 100, 'None', 8);
		songNameInputText.onChange = function(old:String, cur:String) PlayState.SONG.song = cur;

		allowVocalsCheckBox = new PsychUICheckBox(objX, objY + 20, 'Allow Vocals', 80, function()
		{
			PlayState.SONG.needsVoices = allowVocalsCheckBox.checked;
			loadMusic();
		});
		var reloadAudioButton:PsychUIButton = new PsychUIButton(objX + 120, objY, 'Reload Audio', function() loadMusic(true), 80);

		#if mac
		var reloadJsonButton:PsychUIButton = new PsychUIButton(objX + 205, objY, 'Reload JSON', function()
		{
			var cur = Paths.formatToSongPath(songNameInputText.text);
			var curdiff = Highscore.formatSong(cur, PlayState.storyDifficulty);
			var diff = false;
			var loadedChart:SwagSong = try {
				diff = true;
				Song.getChart(curdiff, cur);
			} catch (e) {
				diff = false;
				Song.getChart(cur, cur);
			}
			if(loadedChart == null || !Reflect.hasField(loadedChart, 'song')) //Check if chart is ACTUALLY a chart and valid
			{
				showOutput('Error: File loaded is not a Psych Engine/FNF 0.2.x.x chart.', true);
				return;
			}

			var func:Void->Void = function()
			{
				loadChart(loadedChart);
				Song.chartPath = diff ? curdiff : cur;
				reloadNotesDropdowns();
				prepareReload();
				showOutput('Opened chart "${diff ? curdiff : cur}" successfully!');
			}
					
			if(!ignoreProgressCheckBox.checked) openSubState(new Prompt('Warning: Any unsaved progress\nwill be lost.', func));
			else func();
		}, 80);
		#end

		objY += 65;
		//(x:Float = 0, y:Float = 0, step:Float = 1, defValue:Float = 0, min:Float = -999, max:Float = 999, decimals:Int = 0, ?wid:Int = 60, ?isPercent:Bool = false)
		bpmStepper = new PsychUINumericStepper(objX, objY, 1, 1, 1, 400, 3);
		bpmStepper.onValueChange = function()
		{
			var oldTimes:Array<Float> = cachedSectionTimes.copy();
			PlayState.SONG.bpm = bpmStepper.value;
			adaptNotesToNewTimes(oldTimes);
		};

		scrollSpeedStepper = new PsychUINumericStepper(objX + 90, objY, 0.1, 1, 0.1, 10, 2);
		scrollSpeedStepper.onValueChange = function() PlayState.SONG.speed = scrollSpeedStepper.value;

		audioOffsetStepper = new PsychUINumericStepper(objX + 180, objY, 1, 0, -500, 500, 0);
		audioOffsetStepper.onValueChange = function()
		{
			PlayState.SONG.offset = audioOffsetStepper.value;
			Conductor.offset = audioOffsetStepper.value;
			updateWaveform();
		};

		tab_group.add(new FlxText(songNameInputText.x, songNameInputText.y - 15, 80, 'Song Name:'));
		tab_group.add(songNameInputText);
		tab_group.add(allowVocalsCheckBox);
		tab_group.add(reloadAudioButton);
		#if mac
		tab_group.add(reloadJsonButton);
		#end

		// Find characters
		var characters:Array<String> = [];
		//
		
		objY += 40;
		playerDropDown = new PsychUIDropDownMenu(objX, objY, [''], function(id:Int, character:String)
		{
			PlayState.SONG.player1 = character;
			if(PlayState.SONG.strumLines != null && PlayState.SONG.strumLines[1] != null)
				PlayState.SONG.strumLines[1].characters = [character];
			updateLineTabUI();
			updateJsonData();
			updateHeads(true);
			loadMusic();
			trace('selected $character');
		});
		stageDropDown = new PsychUIDropDownMenu(objX + 140, objY, [''], function(id:Int, stage:String)
		{
			PlayState.SONG.stage = stage;
			StageData.loadDirectory(PlayState.SONG);
			trace('selected $stage');
		});
		
		opponentDropDown = new PsychUIDropDownMenu(objX, objY + 40, [''], function(id:Int, character:String)
		{
			PlayState.SONG.player2 = character;
			if(PlayState.SONG.strumLines != null && PlayState.SONG.strumLines[0] != null)
				PlayState.SONG.strumLines[0].characters = [character];
			updateLineTabUI();
			updateJsonData();
			updateHeads(true);
			loadMusic();
			trace('selected $character');
		});
		
		girlfriendDropDown = new PsychUIDropDownMenu(objX, objY + 80, [''], function(id:Int, character:String)
		{
			PlayState.SONG.gfVersion = character;
			trace('selected $character');
		});
		
		tab_group.add(new FlxText(bpmStepper.x, bpmStepper.y - 15, 50, 'BPM:'));
		tab_group.add(new FlxText(scrollSpeedStepper.x, scrollSpeedStepper.y - 15, 80, 'Scroll Speed:'));
		tab_group.add(new FlxText(audioOffsetStepper.x, audioOffsetStepper.y - 15, 100, 'Audio Offset (ms):'));
		tab_group.add(bpmStepper);
		tab_group.add(scrollSpeedStepper);
		tab_group.add(audioOffsetStepper);

		//dropdowns
		tab_group.add(new FlxText(stageDropDown.x, stageDropDown.y - 15, 80, 'Stage:'));
		tab_group.add(new FlxText(playerDropDown.x, playerDropDown.y - 15, 80, 'Player:'));
		tab_group.add(new FlxText(opponentDropDown.x, opponentDropDown.y - 15, 80, 'Opponent:'));
		tab_group.add(new FlxText(girlfriendDropDown.x, girlfriendDropDown.y - 15, 80, 'Girlfriend:'));
		tab_group.add(stageDropDown);
		tab_group.add(girlfriendDropDown);
		tab_group.add(opponentDropDown);
		tab_group.add(playerDropDown);
	}

	function addFileTab()
	{
		var tab = upperBox.getTab('File');
		var tab_group = tab.menu;
		var btnX = tab.x - upperBox.x;
		var btnY = 1;
		var btnWid = Std.int(tab.width);

		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  New', function()
		{
			var func:Void->Void = function()
			{
				openNewChart();
				reloadNotesDropdowns();
				prepareReload();
			}

			if(!ignoreProgressCheckBox.checked) openSubState(new Prompt('Are you sure you want to start over?', func));
			else func();
		}, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY++;
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Open Chart...', function()
		{
			if(!fileDialog.completed) return;
			upperBox.isMinimized = true;
			upperBox.bg.visible = false;

			fileDialog.open(function()
			{
				try
				{
					var filePath:String = fileDialog.path.replace('\\', '/');
					var loadedChart:SwagSong = Song.parseJSON(fileDialog.data, filePath.substr(filePath.lastIndexOf('/')));
					if(loadedChart == null || !Reflect.hasField(loadedChart, 'song')) //Check if chart is ACTUALLY a chart and valid
					{
						showOutput('Error: File loaded is not a Psych Engine/FNF 0.2.x.x chart.', true);
						return;
					}

					var func:Void->Void = function()
					{
						loadChart(loadedChart);
						Song.chartPath = fileDialog.path;
						reloadNotesDropdowns();
						prepareReload();
						showOutput('Opened chart "${Song.chartPath}" successfully!');
					}
					
					if(!ignoreProgressCheckBox.checked) openSubState(new Prompt('Warning: Any unsaved progress\nwill be lost.', func));
					else func();
				}
				catch(e:Exception)
				{
					showOutput('Error: ${e.message}', true);
					trace(e.stack);
				}
			});
		}, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Open Autosave...', function()
		{
			if(!fileDialog.completed) return;
			upperBox.isMinimized = true;
			upperBox.bg.visible = false;

			if(!FileSystem.exists('backups/'))
			{
				showOutput('The "backups" folder does not exist.', true);
				return;
			}
			
			var fileList:Array<String> = FileSystem.readDirectory('backups/').filter((file:String) -> file.endsWith('.$BACKUP_EXT'));
			if(fileList.length < 1)
			{
				showOutput('No autosave files found.', true);
				return;
			}

			fileList.sort((a:String, b:String) -> (a.toUpperCase() < b.toUpperCase()) ? 1 : -1); //Sort alphabetically descending
			var maxItems:Int = Std.int(Math.min(5, fileList.length));
			var radioGrp:PsychUIRadioGroup = new PsychUIRadioGroup(0, 0, fileList, 25, maxItems, false, 240);
			radioGrp.checked = 0;

			var hei:Float = radioGrp.height + 160;
			openSubState(new BasePrompt(420, hei, 'Choose an Autosave',
				function(state:BasePrompt) {
					upperBox.isMinimized = true;
					upperBox.bg.visible = false;

					var btn:PsychUIButton = new PsychUIButton(state.bg.x + state.bg.width - 40, state.bg.y, 'X', state.close, 40);
					btn.cameras = state.cameras;
					state.add(btn);

					radioGrp.screenCenter(X);
					radioGrp.y = state.bg.y + 80;
					radioGrp.cameras = state.cameras;
					state.add(radioGrp);

					var btn:PsychUIButton = new PsychUIButton(0, radioGrp.y + radioGrp.height + 20, 'Load', function()
					{
						var autosaveName:String = fileList[radioGrp.checked];
						var path:String = 'backups/$autosaveName';
						state.close();

						if(FileSystem.exists(path))
						{
							try
							{
								var loadedChart:SwagSong = Song.parseJSON(File.getContent(path), autosaveName, null);
								if(loadedChart == null || !Reflect.hasField(loadedChart, '__original_path'))
								{
									showOutput('Error: File loaded is not a valid Psych Engine autosave.', true);
									return;
	
								}
	
								var originalPath:String = Reflect.field(loadedChart, '__original_path');
								Reflect.deleteField(loadedChart, '__original_path');
	
								var func:Void->Void = function()
								{
									Song.chartPath = FileSystem.exists(originalPath) ? originalPath : null;
									loadChart(loadedChart);
									reloadNotesDropdowns();
									prepareReload();
	
									showOutput('Opened autosave "$autosaveName" successfully!');
								}
								
								if(!ignoreProgressCheckBox.checked) openSubState(new Prompt('Warning: Any unsaved progress\nwill be lost.', func));
								else func();
							}
							catch(e:Exception)
							{
								showOutput('Error on loading autosave: ${e.message}', true);
							}
						}
						else showOutput('Error! Autosave file selected could not be found, huh??', true);
					});
					btn.cameras = state.cameras;
					btn.screenCenter(X);
					state.add(btn);
				}
			));
		}, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		if(SHOW_EVENT_COLUMN)
		{
			btnY += 20;
			var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Open Events...', function()
			{
				if(!fileDialog.completed) return;
				upperBox.isMinimized = true;
				upperBox.bg.visible = false;
	
				fileDialog.open(function()
				{
					try
					{
						var filePath:String = fileDialog.path.replace('\\', '/');
						var eventsFile:SwagSong = Song.parseJSON(fileDialog.data, filePath.substr(filePath.lastIndexOf('/')));
						if(eventsFile == null || Reflect.hasField(eventsFile, 'scrollSpeed') || eventsFile.events == null)
						{
							showOutput('Error: File loaded is not a Psych Engine chart/events file.', true);
							return;
						}
	
						var loadedEvents:Array<Dynamic> = eventsFile.events;
						if(loadedEvents.length < 1)
						{
							showOutput('Events file loaded is empty.', true);
							return;
						}
	
						openSubState(new BasePrompt('Events Found! Choose an action.',
							function(state:BasePrompt)
							{
								var btnY = 390;
								var btn:PsychUIButton = new PsychUIButton(0, btnY, 'Replace All', function()
								{
									for (event in events)
									{
										if(event != null)
										{
											event.destroy();
											selectedNotes.remove(event);
										}
									}
									undoActions = [];
									events = [];
	
									for (event in loadedEvents)
										events.push(createEvent(event));
	
									softReloadNotes();
									state.close();
									showOutput('Events loaded successfully!');
								});
								btn.normalStyle.bgColor = FlxColor.RED;
								btn.normalStyle.textColor = FlxColor.WHITE;
								btn.screenCenter(X);
								btn.x -= 125;
								btn.cameras = state.cameras;
								state.add(btn);
								
								var btn:PsychUIButton = new PsychUIButton(0, btnY, 'Add', function()
								{
									for (event in loadedEvents)
										events.push(createEvent(event));
	
									softReloadNotes();
									state.close();
									showOutput('Events added successfully!');
								});
								btn.screenCenter(X);
								btn.cameras = state.cameras;
								state.add(btn);
						
								var btn:PsychUIButton = new PsychUIButton(0, btnY, 'Cancel', state.close);
								btn.screenCenter(X);
								btn.x += 125;
								btn.cameras = state.cameras;
								state.add(btn);
							}
						));
					}
					catch(e:Exception)
					{
						showOutput('Error: ${e.message}', true);
						trace(e.stack);
					}
				});
			}, btnWid);
			btn.text.alignment = LEFT;
			tab_group.add(btn);
		}

		btnY++;
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Save', function()
		{
			if(!fileDialog.completed) return;
			upperBox.isMinimized = true;
			upperBox.bg.visible = false;

			saveChart();
		}, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Save as...', function()
		{
			if(!fileDialog.completed) return;
			upperBox.isMinimized = true;
			upperBox.bg.visible = false;

			saveChart(false);
		},btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		if(SHOW_EVENT_COLUMN)
		{
			btnY += 20;
			var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Save Events...', function()
			{
				if(!fileDialog.completed) return;
				upperBox.isMinimized = true;
	
				updateChartData();
				fileDialog.save('events.json', PsychJsonPrinter.print({events: PlayState.SONG.events, format: 'psych_v1'}, ['events']),
					function() showOutput('Events saved successfully to: ${fileDialog.path}'), null,
					function() showOutput('Error on saving events!', true));
			}, btnWid);
			btn.text.alignment = LEFT;
			tab_group.add(btn);
		}

		btnY++;
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Reload Chart', function()
		{
			var func:Void->Void = function()
			{
				if(Song.chartPath == null)
				{
					showOutput('You must save/load a Chart first to Reload it!', true);
					return;
				}
	
				if(FileSystem.exists(Song.chartPath))
				{
					try
					{
						var reloadedChart:SwagSong = Song.parseJSON(File.getContent(Song.chartPath));
						loadChart(reloadedChart);
						reloadNotesDropdowns();
						prepareReload();
						showOutput('Chart reloaded successfully!');
					}
					catch(e:Exception)
					{
						showOutput('Error: ${e.message}', true);
						trace(e.stack);
					}
				}
				else showOutput('You must save/load a Chart first to Reload it!', true);
			}

			if(!ignoreProgressCheckBox.checked) openSubState(new Prompt('Warning: Any unsaved progress will be lost', func));
			else func();
		}, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);
		
		btnY++;
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Save (V-Slice)...', function()
		{
			if(!fileDialog.completed) return;
			upperBox.isMinimized = true;
			upperBox.bg.visible = false;

			fileDialog.openDirectory('Save V-Slice Chart/Metadata JSONs', function()
			{
				try
				{
					var path:String = fileDialog.path.replace('\\', '/');

					var chartName:String = Paths.formatToSongPath(PlayState.SONG.song) + '.json';
					chartName = chartName.substring(chartName.lastIndexOf('/')+1, chartName.lastIndexOf('.'));

					var chartFile:String = '$path/$chartName-chart.json';
					var metadataFile:String = '$path/$chartName-metadata.json';

					updateChartData();
					var pack:VSlicePackage = VSlice.export(PlayState.SONG);

					ClientPrefs.toggleVolumeKeys(false);
					openSubState(new BasePrompt('Metadata',
						function(state:BasePrompt)
						{
							var btnX = 640;
							var btnY = 400;
							var btn:PsychUIButton = new PsychUIButton(btnX, btnY, 'Save', function()
							{
								overwriteSavedSomething = false;
								overwriteCheck(chartFile, '$chartName-chart.json', PsychJsonPrinter.print(pack.chart, ['events', 'notes', 'scrollSpeed']), function()
								{
									overwriteCheck(metadataFile, '$chartName-metadata.json', PsychJsonPrinter.print(pack.metadata, ['characters', 'difficulties', 'timeChanges']), function()
									{
										if(overwriteSavedSomething)
											showOutput('Files saved successfully to: $path!');
									});
								});
								state.close();
							});
							btn.normalStyle.bgColor = FlxColor.GREEN;
							btn.normalStyle.textColor = FlxColor.WHITE;
							btn.cameras = state.cameras;
							state.add(btn);
							
							var btn:PsychUIButton = new PsychUIButton(btnX + 100, btnY, 'Cancel', state.close);
							btn.cameras = state.cameras;
							state.add(btn);
							
							var textX = FlxG.width/2 - 155;
							var textY = 360;
							var artistInput:PsychUIInputText = new PsychUIInputText(textX, textY, 120, pack.metadata.artist, 8);
							artistInput.cameras = state.cameras;
							artistInput.onChange = function(old:String, cur:String) pack.metadata.artist = cur;

							var charterInput:PsychUIInputText = new PsychUIInputText(textX + 190, textY, 120, pack.metadata.charter, 8);
							charterInput.cameras = state.cameras;
							charterInput.onChange = function(old:String, cur:String) pack.metadata.charter = cur;
							
							var artistTxt:FlxText = new FlxText(artistInput.x, artistInput.y - 15, 100, 'Artist/Composer:');
							artistTxt.cameras = state.cameras;
							var charterTxt:FlxText = new FlxText(charterInput.x, charterInput.y - 15, 100, 'Charter:');
							charterTxt.cameras = state.cameras;
							state.add(artistTxt);
							state.add(charterTxt);
							state.add(artistInput);
							state.add(charterInput);
						}
					));

					//trace(pack.chart);
					//trace(pack.metadata);
					//trace(chartName, chartFile, metadataFile);
				}
				catch(e:Exception)
				{
					showOutput('Error: ${e.message}', true);
					trace(e.stack);
				}
			});
		},btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Psych to V-Slice...', function()
		{
			if(!fileDialog.completed) return;
			upperBox.isMinimized = true;
			upperBox.bg.visible = false;

			fileDialog.open('song.json', 'Open a Psych Engine Chart JSON', function()
			{
				var filePath:String = fileDialog.path.replace('\\', '/');
				var loadedChart:SwagSong = Song.parseJSON(fileDialog.data, filePath.substr(filePath.lastIndexOf('/')));
				if(loadedChart == null || !Reflect.hasField(loadedChart, 'song')) //Check if chart is ACTUALLY a chart and valid
				{
					showOutput('Error: File loaded is not a Psych Engine 0.x.x/FNF 0.2.x.x chart.', true);
					return;
				}

				var pack:VSlicePackage = VSlice.export(loadedChart);
				if(pack.chart == null || pack.metadata == null)
				{
					showOutput('Error: Chart loaded is invalid.', true);
					return;
				}

				ClientPrefs.toggleVolumeKeys(false);
				openSubState(new BasePrompt('Metadata',
					function(state:BasePrompt)
					{
						var songName:String = Paths.formatToSongPath(pack.metadata.songName);
						var parentFolder:String = filePath.substring(0, filePath.lastIndexOf('/')+1);
						var artistInput, charterInput, difficultiesInput:PsychUIInputText = null;

						var btnX = 640;
						var btnY = 400;
						var btn:PsychUIButton = new PsychUIButton(btnX, btnY, 'Save', function()
						{
							try
							{
								var diffs:Array<String> = pack.metadata.playData.difficulties;
								if(diffs != null && diffs.length > 0)
								{
									var diffsFound:Array<String> = [];
									var defaultDiff:String = Paths.formatToSongPath(Difficulty.getDefault());
									for (diff in diffs)
									{
										var diffPostfix:String = (diff != defaultDiff) ? '-$diff' : '';
										var chartToFind:String = parentFolder + songName + diffPostfix + '.json';
										if(FileSystem.exists(chartToFind))
										{
											var diffChart:SwagSong = Song.parseJSON(File.getContent(chartToFind), songName + diffPostfix);
											if(diffChart != null)
											{
												var subpack:VSlicePackage = VSlice.export(diffChart);
												var	diffSpeed:Null<Float> = subpack.chart.scrollSpeed.get(diff);
												var diffNotes:Array<VSliceNote> = subpack.chart.notes.get(diff);
												if(diffSpeed != null && diffNotes != null)
												{
													pack.chart.scrollSpeed.set(diff, diffSpeed);
													pack.chart.notes.set(diff, diffNotes);
												}
												//trace(diff, diffSpeed, diffNotes.length);
											}
										}
										else trace('File not found: $chartToFind');
									}
									
									var chartToFind:String = parentFolder + 'events.json';
									if(FileSystem.exists(chartToFind))
									{
										var eventsChart:SwagSong = Song.parseJSON(File.getContent(chartToFind), 'events');
										if(eventsChart != null)
										{
											var subpack:VSlicePackage = VSlice.export(eventsChart);
											if(subpack.chart.events != null && subpack.chart.events.length > 0)
											{
												for (event in subpack.chart.events)
												{
													if(event == null) continue;
													pack.chart.events.push(event);
												}
											}
											@:privateAccess pack.chart.events.sort(VSlice.sortByTime);
										}
									}

									fileDialog.openDirectory('Save V-Slice Chart/Metadata JSONs', function()
									{
										overwriteSavedSomething = false;
										var path:String = fileDialog.path.replace('\\', '/');
										if(path.endsWith('/')) path = path.substr(0, path.length-1);
										overwriteCheck('$path/$songName-chart.json', '$songName-chart.json', PsychJsonPrinter.print(pack.chart, ['events', 'notes', 'scrollSpeed']), function()
										{
											overwriteCheck('$path/$songName-metadata.json', '$songName-metadata.json', PsychJsonPrinter.print(pack.metadata, ['characters', 'difficulties', 'timeChanges']), function()
											{
												if(overwriteSavedSomething)
													showOutput('Files saved successfully to: $path!');
											});
										});
									});
								}
								else showOutput('Error: You need atleast one difficulty to export.', true);
							}
							catch(e:Exception)
							{
								showOutput('Error: ${e.message}', true);
								trace(e.stack);
							}
							state.close();
						});
						btn.normalStyle.bgColor = FlxColor.GREEN;
						btn.normalStyle.textColor = FlxColor.WHITE;
						btn.cameras = state.cameras;
						state.add(btn);
						
						var btn:PsychUIButton = new PsychUIButton(btnX + 100, btnY, 'Cancel', state.close);
						btn.cameras = state.cameras;
						state.add(btn);
						
						var textX = FlxG.width/2 - 180;
						var textY = 360;
						artistInput = new PsychUIInputText(textX, textY, 120, pack.metadata.artist, 8);
						artistInput.cameras = state.cameras;
						artistInput.onChange = function(old:String, cur:String) pack.metadata.artist = cur;
	
						charterInput = new PsychUIInputText(textX + 150, textY, 120, pack.metadata.charter, 8);
						charterInput.cameras = state.cameras;
						charterInput.onChange = function(old:String, cur:String) pack.metadata.charter = cur;

						var diffs:Array<String> = pack.metadata.playData.difficulties;
						if(diffs == null || diffs.length < 0) pack.metadata.playData.difficulties = diffs = ['easy', 'normal', 'hard'];
						difficultiesInput = new PsychUIInputText(textX, textY + 42, 160, diffs.join(', '), 8);
						difficultiesInput.cameras = state.cameras;
						difficultiesInput.forceCase = LOWER_CASE;
						difficultiesInput.onChange = function(old:String, cur:String)
						{
							pack.metadata.playData.difficulties = cur.split(',');

							var diffs:Array<String> = pack.metadata.playData.difficulties;
							for (num => diff in diffs)
								diffs[num] = Paths.formatToSongPath(diff);

							while(diffs.contains('')) //Clear invalids cuz people might be stupid
								diffs.remove('');
						}
						
						var artistTxt:FlxText = new FlxText(artistInput.x, artistInput.y - 15, 100, 'Artist/Composer:');
						artistTxt.cameras = state.cameras;
						var charterTxt:FlxText = new FlxText(charterInput.x, charterInput.y - 15, 100, 'Charter:');
						charterTxt.cameras = state.cameras;
						var difficultiesTxt:FlxText = new FlxText(difficultiesInput.x, difficultiesInput.y - 15, 100, 'Difficulties:');
						difficultiesTxt.cameras = state.cameras;
						state.add(artistTxt);
						state.add(charterTxt);
						state.add(difficultiesTxt);
						state.add(artistInput);
						state.add(charterInput);
						state.add(difficultiesInput);
					}
				));
			});
		},btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  V-Slice to Psych...', function()
		{
			if(!fileDialog.completed) return;
			upperBox.isMinimized = true;
			upperBox.bg.visible = false;

			fileDialog.open('chart.json', 'Open a V-Slice Chart file', function()
			{
				var chart:VSliceChart = cast Json.parse(fileDialog.data);
				if(chart == null || chart.version == null || chart.notes == null || chart.scrollSpeed == null)
				{
					showOutput('Error: File loaded is not a valid FNF V-Slice chart.', true);
					return;
				}

				fileDialog.open('metadata.json', 'Open a V-Slice Metadata file', function()
				{
					var metadata:VSliceMetadata = cast Json.parse(fileDialog.data);
					if(metadata == null || metadata.version == null || metadata.playData == null || metadata.songName == null ||
						metadata.playData.difficulties == null || metadata.timeChanges == null || metadata.timeChanges.length < 1)
					{
						showOutput('Error: File loaded is not a valid FNF V-Slice metadata.', true);
						return;
					}

					try
					{
						var pack:PsychPackage = VSlice.convertToPsych(chart, metadata);
						if(pack.difficulties != null)
						{
							fileDialog.openDirectory('Save Converted Psych JSONs', function()
							{
								var path:String = fileDialog.path.replace('\\', '/');
								if(!path.endsWith('/')) path += '/';

								var diffs:Array<String> = metadata.playData.difficulties.copy();
								var defaultDiff:String = Paths.formatToSongPath(Difficulty.getDefault());
								function nextChart()
								{
									while(diffs.length > 0)
									{
										var diffName:String = diffs[0];
										diffs.remove(diffName);
										if(!pack.difficulties.exists(diffName)) continue;
		
										var diffPostfix:String = (diffName != defaultDiff) ? '-$diffName' : '';
										var chartData:SwagSong = pack.difficulties.get(diffName);
										var chartName:String = Paths.formatToSongPath(chartData.song) + diffPostfix + '.json';
										overwriteCheck(path + chartName, chartName, PsychJsonPrinter.print(chartData, ['sectionNotes', 'events']), nextChart, true);
										return;
									}
	
									if(pack.events != null)
									{
										overwriteCheck(path + 'events.json', 'events.json', PsychJsonPrinter.print(pack.events, ['events']), function()
										{
											if(overwriteSavedSomething)
												showOutput('Files saved successfully to: ${fileDialog.path}!');
										}, true);
									}
									else if(overwriteSavedSomething)
										showOutput('Files saved successfully to: ${fileDialog.path}!');
								}
								
								overwriteSavedSomething = false;
								nextChart();
							});
						}
						else showOutput('Error: No difficulties found.');
					}
					catch(e:Exception)
					{
						showOutput('Error: ${e.message}', true);
						trace(e.stack);
					}
				});
			});
		},btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);
		
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Update (Legacy)...', function()
		{
			if(!fileDialog.completed) return;
			upperBox.isMinimized = true;
			upperBox.bg.visible = false;

			fileDialog.open(function()
			{
				var oldSong = PlayState.SONG;
				try
				{
					var filePath:String = fileDialog.path.replace('\\', '/');
					filePath = filePath.substring(filePath.lastIndexOf('/')+1, filePath.lastIndexOf('.'));

					var loadedChart:SwagSong = Song.parseJSON(fileDialog.data, filePath, '');
					if(loadedChart == null || !Reflect.hasField(loadedChart, 'song')) //Check if chart is ACTUALLY a chart and valid
					{
						showOutput('Error: File loaded is not a Psych Engine 0.x.x/FNF 0.2.x.x chart.', true);
						return;
					}

					var fmt:String = loadedChart.format;
					if(fmt == null || fmt.length < 1)
						fmt = loadedChart.format = 'unknown';

					if(!fmt.startsWith('psych_v1'))
					{
						loadedChart.format = 'psych_v1_convert';
						Song.convert(loadedChart);
						File.saveContent(fileDialog.path, PsychJsonPrinter.print(loadedChart, ['sectionNotes', 'events']));
						showOutput('Updated "$filePath" from format "$fmt" to "psych_v1" successfully!');
					}
					else showOutput('Chart is already up-to-date! Format: "$fmt"', true);
				}
				catch(e:Exception)
				{
					showOutput('Error: ${e.message}', true);
					trace(e.stack);
				}
			});
		}, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY++;
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Preview (F12)', openEditorPlayState, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);
		
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Playtest (Enter)', goToPlayState, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY++;
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Exit', function()
		{
			PlayState.chartingMode = false;
			MusicBeatState.switchState(new states.editors.MasterEditorMenu());
			FlxG.sound.playMusic(Paths.music('freakyMenu'));
			FlxG.mouse.visible = false;
		}, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);
	}

	var lockedEvents:Bool = false;
	function addEditTab()
	{
		var tab = upperBox.getTab('Edit');
		var tab_group = tab.menu;
		var btnX = tab.x - upperBox.x;
		var btnY = 1;
		var btnWid = Std.int(tab.width);

		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Undo', undo, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Redo', redo, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY++;
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Select All', function()
		{
			var sel = selectedNotes;
			selectedNotes = curRenderedNotes.members.copy();
			addUndoAction(SELECT_NOTE, {old: sel, current: selectedNotes.copy()});
			onSelectNote();
			trace('Notes selected: ' + selectedNotes.length);
		}, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		if(SHOW_EVENT_COLUMN)
		{
			btnY++;
			btnY += 20;
			var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Lock Events', btnWid);
			btn.onClick = function()
			{
				lockedEvents = !lockedEvents;
				if(lockedEvents) btn.text.text = '  Unlock Events';
				else btn.text.text = '  Lock Events';
				eventLockOverlay.visible = lockedEvents;
	
				if(selectedNotes.length >= 1)
				{
					var sel = selectedNotes;
					var onlyNotes = selectedNotes.filter((note:MetaNote) -> !note.isEvent);
					resetSelectedNotes();
					selectedNotes = onlyNotes;
					addUndoAction(SELECT_NOTE, {old: sel, current: selectedNotes.copy()});
					if(selectedNotes.length == 1) onSelectNote();
				}
				softReloadNotes();
			};
			btn.text.alignment = LEFT;
			tab_group.add(btn);
		}
		
		btnY++;
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Autosave Settings...', btnWid);
		btn.onClick = function()
		{
			upperBox.isMinimized = true;
			upperBox.bg.visible = false;
			openSubState(new BasePrompt(400, 160, 'Autosave Settings',
				function(state:BasePrompt)
				{
					var btn:PsychUIButton = new PsychUIButton(state.bg.x + state.bg.width - 40, state.bg.y, 'X', state.close, 40);
					btn.cameras = state.cameras;
					state.add(btn);

					var checkbox:PsychUICheckBox = null;
					var timeStepper:PsychUINumericStepper = null;

					timeStepper = new PsychUINumericStepper(state.bg.x + 50, state.bg.y + 90, 1, autoSaveCap, 1, 30, 0);
					timeStepper.onValueChange = function() {
						autoSaveTime = 0;
						checkbox.checked = true;
						autoSaveCap = chartEditorSave.data.autoSave = Std.int(timeStepper.value);
					};
					timeStepper.cameras = state.cameras;

					checkbox = new PsychUICheckBox(timeStepper.x + 80, timeStepper.y, 'Enabled', 60, function() {
						autoSaveTime = 0;
						autoSaveCap = chartEditorSave.data.autoSave = checkbox.checked ? Std.int(timeStepper.value) : 0;
					});
					checkbox.checked = (autoSaveCap > 0);
					checkbox.cameras = state.cameras;
					
					var maxFileStepper:PsychUINumericStepper = new PsychUINumericStepper(checkbox.x + 140, checkbox.y, 1, backupLimit, 0, 50, 0);
					maxFileStepper.onValueChange = function() {
						autoSaveTime = 0;
						checkbox.checked = true;
						chartEditorSave.data.backupLimit = backupLimit = Std.int(maxFileStepper.value);
					};
					maxFileStepper.cameras = state.cameras;

					var txt1:FlxText = new FlxText(timeStepper.x, timeStepper.y - 15, 100, 'Time (in minutes):');
					txt1.cameras = state.cameras;
					var txt2:FlxText = new FlxText(maxFileStepper.x, maxFileStepper.y - 15, 100, 'File Limit:');
					txt2.cameras = state.cameras;

					state.add(txt1);
					state.add(txt2);
					state.add(checkbox);
					state.add(timeStepper);
					state.add(maxFileStepper);
				}
			));

		};
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY++;
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Clear All Notes', function()
		{
			var func:Void->Void = function()
			{
				resetSelectedNotes();
				addUndoAction(DELETE_NOTE, {notes: notes.copy()});
				notes = [];
				loadSection();
			}

			if(!ignoreProgressCheckBox.checked) openSubState(new Prompt('Delete all Notes in the song?', func));
			else func();
		}, btnWid);
		btn.normalStyle.bgColor = FlxColor.RED;
		btn.normalStyle.textColor = FlxColor.WHITE;
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		if(SHOW_EVENT_COLUMN)
		{
			btnY += 20;
			var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Clear All Events', function()
			{
				var func:Void->Void = function()
				{
					resetSelectedNotes();
					addUndoAction(DELETE_NOTE, {events: events.copy()});
					events = [];
					loadSection();
				}
	
				if(!ignoreProgressCheckBox.checked) openSubState(new Prompt('Delete all Events in the song?', func));
				else func();
			}, btnWid);
			btn.normalStyle.bgColor = FlxColor.RED;
			btn.normalStyle.textColor = FlxColor.WHITE;
			btn.text.alignment = LEFT;
			tab_group.add(btn);
		}
	}

	var showLastGridButton:PsychUIButton;
	var showNextGridButton:PsychUIButton;
	var noteTypeLabelsButton:PsychUIButton;
	var vortexEditorButton:PsychUIButton;
	function addViewTab()
	{
		var tab = upperBox.getTab('View');
		var tab_group = tab.menu;
		var btnX = tab.x - upperBox.x;
		var btnY = 1;
		var btnWid = Std.int(tab.width);

		if(chartEditorSave.data.waveformEnabled != null)
			waveformEnabled = chartEditorSave.data.waveformEnabled;
		if(chartEditorSave.data.waveformTarget != null)
			waveformTarget = chartEditorSave.data.waveformTarget;
		if(chartEditorSave.data.waveformColor != null)
			waveformSprite.color = CoolUtil.colorFromString(chartEditorSave.data.waveformColor);

		showLastGridButton = new PsychUIButton(btnX, btnY, '', function()
		{
			showPreviousSection = !showPreviousSection;
			updateGridVisibility();
		}, btnWid);
		showLastGridButton.text.alignment = LEFT;
		tab_group.add(showLastGridButton);

		btnY += 20;
		showNextGridButton = new PsychUIButton(btnX, btnY, '', function()
		{
			showNextSection = !showNextSection;
			updateGridVisibility();
		}, btnWid);
		showNextGridButton.text.alignment = LEFT;
		tab_group.add(showNextGridButton);

		btnY++;
		btnY += 20;
		noteTypeLabelsButton = new PsychUIButton(btnX, btnY, '', function()
		{
			showNoteTypeLabels = !showNoteTypeLabels;
			updateGridVisibility();
		}, btnWid);
		noteTypeLabelsButton.text.alignment = LEFT;
		tab_group.add(noteTypeLabelsButton);

		btnY++;
		btnY += 20;
		vortexEditorButton = new PsychUIButton(btnX, btnY, vortexEnabled ? '  Vortex Editor ON' : '  Vortex Editor OFF', function()
		{
			vortexEnabled = !vortexEnabled;
			chartEditorSave.data.vortex = vortexEnabled;
			vortexIndicator.visible = strumLineNotes.visible = strumLineNotes.active = vortexEnabled;
			vortexEditorButton.text.text = vortexEnabled ? '  Vortex Editor ON' : '  Vortex Editor OFF';

			for (note in strumLineNotes)
			{
				note.playAnim('static');
				note.resetAnim = 0;
			}
			prevGridBg.vortexLineEnabled = gridBg.vortexLineEnabled = nextGridBg.vortexLineEnabled = vortexEnabled;
		}, btnWid);
		vortexEditorButton.text.alignment = LEFT;
		tab_group.add(vortexEditorButton);
		
		btnY++;
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Waveform...', function()
		{
			ClientPrefs.toggleVolumeKeys(false);
			var labels:Array<String> = ['Instrumental', 'Per-Line Voices'];
			for (lbl in voiceTrackLabels) labels.push(lbl);
			var promptH:Int = Std.int(Math.max(200, 115 + labels.length * 25));

			openSubState(new BasePrompt(360, promptH, 'Waveform Settings',
				function(state:BasePrompt) {
					upperBox.isMinimized = true;
					upperBox.bg.visible = false;

					var btn:PsychUIButton = new PsychUIButton(state.bg.x + state.bg.width - 40, state.bg.y, 'X', state.close, 40);
					btn.cameras = state.cameras;
					state.add(btn);

					var check:PsychUICheckBox = new PsychUICheckBox(state.bg.x + 30, state.bg.y + 80, 'Enabled', 60);
					check.onClick = function()
					{
						chartEditorSave.data.waveformEnabled = waveformEnabled = check.checked;
						updateWaveform();
					};
					check.cameras = state.cameras;
					check.checked = waveformEnabled;
					state.add(check);

					var waveformC:String = (chartEditorSave.data.waveformColor != null) ? chartEditorSave.data.waveformColor : '0000FF';
					var input:PsychUIInputText = new PsychUIInputText(check.x, check.y + 50, 60, waveformC, 10);
					input.onChange = function(old:String, cur:String)
					{
						chartEditorSave.data.waveformColor = cur;
						if(waveformTarget != PER_LINE)
							waveformSprite.color = CoolUtil.colorFromString(cur);
					}
					input.maxLength = 6;
					input.filterMode = ONLY_HEXADECIMAL;
					input.cameras = state.cameras;
					input.forceCase = UPPER_CASE;

					var radioGrp:PsychUIRadioGroup = new PsychUIRadioGroup(check.x + 115, check.y, labels);
					radioGrp.cameras = state.cameras;
					radioGrp.onClick = function()
					{
						if(radioGrp.checked == 0)
							waveformTarget = INST;
						else if(radioGrp.checked == 1)
							waveformTarget = PER_LINE;
						else
						{
							waveformTarget = CUSTOM;
							waveformVoiceIndex = radioGrp.checked - 2;
						}
						chartEditorSave.data.waveformTarget = waveformTarget;
						updateWaveform();
					};
					radioGrp.checked = switch(waveformTarget)
					{
						case INST: 0;
						case PER_LINE: 1;
						case CUSTOM: Std.int(FlxMath.bound(waveformVoiceIndex + 2, 0, labels.length - 1));
						case PLAYER: allVoiceTracks.indexOf(vocals) >= 0 ? allVoiceTracks.indexOf(vocals) + 2 : 0;
						case OPPONENT: allVoiceTracks.indexOf(opponentVocals) >= 0 ? allVoiceTracks.indexOf(opponentVocals) + 2 : 0;
						default: 0;
					};
					state.add(radioGrp);

					var txt1:FlxText = new FlxText(input.x, input.y - 15, 80, 'Color (Hex):');
					txt1.cameras = state.cameras;
					state.add(txt1);
					state.add(input);
				}
			));
		}, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Go to...', function()
		{
			upperBox.isMinimized = true;
			upperBox.bg.visible = false;
			openSubState(new BasePrompt(420, 200, 'Go to Time/Section:',
				function(state:BasePrompt)
				{
					var curTime:Float = Conductor.songPosition;
					var currentSec:Int = curSec;

					var timeStepper:PsychUINumericStepper = new PsychUINumericStepper(state.bg.x + 100, state.bg.y + 90, 1, Math.floor(curTime)/1000, 0, FlxG.sound.music.length/1000 - 0.01, 2, 80);
					timeStepper.cameras = state.cameras;
					var sectionStepper:PsychUINumericStepper = new PsychUINumericStepper(timeStepper.x + 160, timeStepper.y, 1, currentSec, 0, PlayState.SONG.notes.length - 1, 0);
					sectionStepper.cameras = state.cameras;

					var txt1:FlxText = new FlxText(timeStepper.x, timeStepper.y - 15, 100, 'Time (in seconds):');
					var txt2:FlxText = new FlxText(sectionStepper.x, sectionStepper.y - 15, 100, 'Section:');
					txt1.cameras = state.cameras;
					txt2.cameras = state.cameras;
					state.add(txt1);
					state.add(txt2);
					state.add(timeStepper);
					state.add(sectionStepper);

					var timeTxt:FlxText = new FlxText(15, state.bg.y + state.bg.height - 75, 230, '', 16);
					timeTxt.alignment = CENTER;
					timeTxt.screenCenter(X);
					timeTxt.cameras = state.cameras;
					state.add(timeTxt);
					function updateTime()
					{
						var tm:String = FlxStringUtil.formatTime(curTime / 1000, true);
						var ln:String = FlxStringUtil.formatTime(FlxG.sound.music.length / 1000, true);
						timeTxt.text = '$tm / $ln';
					}
					updateTime();

					timeStepper.onValueChange = function()
					{
						curTime = timeStepper.value * 1000;
						for (i => time in cachedSectionTimes)
						{
							if(time <= curTime)
								currentSec = i;
							else break;
						}
						updateTime();
					};
					sectionStepper.onValueChange = function()
					{
						currentSec = Std.int(sectionStepper.value);
						curTime = cachedSectionTimes[currentSec] + 0.000001;
						updateTime();
					};

					var btn:PsychUIButton = new PsychUIButton(0, timeTxt.y + 30, 'Go To', function()
					{
						curSec = currentSec;
						FlxG.sound.music.time = FlxMath.bound(curTime, 0, FlxG.sound.music.length - 1);
						loadSection();
						state.close();
					});
					btn.cameras = state.cameras;
					btn.screenCenter(X);
					btn.x -= 60;
					state.add(btn);

					var btn:PsychUIButton = new PsychUIButton(0, btn.y, 'Cancel', state.close);
					btn.cameras = state.cameras;
					btn.screenCenter(X);
					btn.x += 60;
					state.add(btn);
				}
			));
		}, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY++;
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Theme...', function()
		{
			if(!fileDialog.completed) return;
			upperBox.isMinimized = true;
			upperBox.bg.visible = false;

			openSubState(new BasePrompt(500, 260, 'Chart Editor Theme',
				function(state:BasePrompt)
				{
					var btn:PsychUIButton = new PsychUIButton(state.bg.x + state.bg.width - 40, state.bg.y, 'X', state.close, 40);
					btn.cameras = state.cameras;
					state.add(btn);

					var btnY = 320;
					var btn:PsychUIButton = new PsychUIButton(0, btnY, 'Light', changeTheme.bind(LIGHT));
					btn.screenCenter(X);
					btn.x -= 180;
					btn.cameras = state.cameras;
					state.add(btn);
			
					var btn:PsychUIButton = new PsychUIButton(0, btnY, 'Dark', changeTheme.bind(DARK));
					btn.screenCenter(X);
					btn.x -= 60;
					btn.cameras = state.cameras;
					state.add(btn);
					
					var btn:PsychUIButton = new PsychUIButton(0, btnY, 'Default', changeTheme.bind(DEFAULT));
					btn.screenCenter(X);
					btn.cameras = state.cameras;
					btn.x += 60;
					state.add(btn);
			
					var btn:PsychUIButton = new PsychUIButton(0, btnY, 'V-Slice', changeTheme.bind(VSLICE));
					btn.screenCenter(X);
					btn.x += 180;
					btn.cameras = state.cameras;
					state.add(btn);

					btnY += 60;
					var btn:PsychUIButton = new PsychUIButton(0, btnY, 'Custom', changeTheme.bind(CUSTOM));
					btn.screenCenter(X);
					btn.x -= 180;
					btn.cameras = state.cameras;
					state.add(btn);

					var customBgC:String = '303030';
					if(chartEditorSave.data.customBgColor != null)
						customBgC = chartEditorSave.data.customBgColor;

					var input:PsychUIInputText = new PsychUIInputText(0, btnY, 80, customBgC, 10);
					input.maxLength = 6;
					input.filterMode = ONLY_HEXADECIMAL;
					input.forceCase = UPPER_CASE;
					input.screenCenter(X);
					input.x -= 60;
					input.cameras = state.cameras;
					input.onChange = function(old:String, cur:String)
					{
						chartEditorSave.data.customBgColor = cur;
						changeTheme(CUSTOM);
					}

					var txt:FlxText = new FlxText(input.x, input.y - 15, 120, 'BG Color:');
					txt.cameras = state.cameras;
					state.add(txt);
					state.add(input);

					var customGridC:Array<String> = ['DFDFDF', 'BFBFBF'];
					if(chartEditorSave.data.customGridColors != null && chartEditorSave.data.customGridColors.length > 1)
						customGridC = chartEditorSave.data.customGridColors;

					var input:PsychUIInputText = new PsychUIInputText(0, btnY, 80, customGridC[0], 10);
					input.maxLength = 6;
					input.filterMode = ONLY_HEXADECIMAL;
					input.forceCase = UPPER_CASE;
					input.screenCenter(X);
					input.x += 60;
					input.cameras = state.cameras;
					input.onChange = function(old:String, cur:String)
					{
						chartEditorSave.data.customGridColors[0] = cur;
						changeTheme(CUSTOM);
					}

					var txt:FlxText = new FlxText(input.x, input.y - 15, 120, 'Grid Colors:');
					txt.cameras = state.cameras;
					state.add(txt);
					state.add(input);

					var input:PsychUIInputText = new PsychUIInputText(0, btnY + 30, 80, customGridC[1], 10);
					input.maxLength = 6;
					input.filterMode = ONLY_HEXADECIMAL;
					input.forceCase = UPPER_CASE;
					input.screenCenter(X);
					input.x += 60;
					input.cameras = state.cameras;
					input.onChange = function(old:String, cur:String)
					{
						chartEditorSave.data.customGridColors[1] = cur;
						changeTheme(CUSTOM);
					}
					state.add(input);

					var customGridOtherC:Array<String> = ['5F5F5F', '4A4A4A'];
					if(chartEditorSave.data.customNextGridColors != null && chartEditorSave.data.customNextGridColors.length > 1)
						customGridOtherC = chartEditorSave.data.customNextGridColors;

					var input:PsychUIInputText = new PsychUIInputText(0, btnY, 80, customGridOtherC[0], 10);
					input.maxLength = 6;
					input.filterMode = ONLY_HEXADECIMAL;
					input.forceCase = UPPER_CASE;
					input.screenCenter(X);
					input.x += 180;
					input.cameras = state.cameras;
					input.onChange = function(old:String, cur:String)
					{
						chartEditorSave.data.customNextGridColors[0] = cur;
						changeTheme(CUSTOM);
					}

					var txt:FlxText = new FlxText(input.x, input.y - 15, 120, 'Next Grid Colors:');
					txt.cameras = state.cameras;
					state.add(txt);
					state.add(input);

					var input:PsychUIInputText = new PsychUIInputText(0, btnY + 30, 80, customGridOtherC[1], 10);
					input.maxLength = 6;
					input.filterMode = ONLY_HEXADECIMAL;
					input.forceCase = UPPER_CASE;
					input.screenCenter(X);
					input.x += 180;
					input.cameras = state.cameras;
					input.onChange = function(old:String, cur:String)
					{
						chartEditorSave.data.customNextGridColors[1] = cur;
						changeTheme(CUSTOM);
					}
					state.add(input);
				}
			));
		}, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Reset UI Boxes', function()
		{
			mainBox.setPosition(mainBoxPosition.x, mainBoxPosition.y);
			infoBox.setPosition(infoBoxPosition.x, infoBoxPosition.y);
			UIEvent(PsychUIBox.DROP_EVENT, btn); //to force a save
		}, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);
	}

	function updateChartData()
	{
		for (secNum => section in PlayState.SONG.notes)
			PlayState.SONG.notes[secNum].sectionNotes = [];

		notes.sort(PlayState.sortByTime);
		var noteSec:Int = 0;
		var nextSectionTime:Float = cachedSectionTimes[noteSec + 1];
		var curSectionTime:Float = cachedSectionTimes[noteSec];

		for (num => note in notes)
		{
			if(note == null) continue;

			while(cachedSectionTimes[noteSec + 1] <= note.strumTime)
			{
				noteSec++;
				nextSectionTime = cachedSectionTimes[noteSec + 1];
				curSectionTime = cachedSectionTimes[noteSec];
			}

			var arr:Array<Dynamic> = PlayState.SONG.notes[noteSec].sectionNotes;
			//trace('Added note with time ${note.songData[0]} at section $noteSec');
			arr.push(note.songData);
		}

		events.sort(PlayState.sortByTime);
		PlayState.SONG.events = [];
		for (event in events)
			PlayState.SONG.events.push(event.songData);
	}

	function saveChart(canQuickSave:Bool = true)
	{
		updateChartData();
		var chartData:String = PsychJsonPrinter.print(PlayState.SONG, ['sectionNotes', 'events']);
		if(canQuickSave && Song.chartPath != null)
		{
			File.saveContent(Song.chartPath, chartData);
			showOutput('Chart saved successfully to: ${Song.chartPath}');
		}
		else
		{
			var chartName:String = Paths.formatToSongPath(PlayState.SONG.song) + '.json';
			if(Song.chartPath != null) chartName = Song.chartPath.substr(Song.chartPath.lastIndexOf('/')).trim();
			fileDialog.save(chartName, chartData,
				function()
				{
					var newPath:String = fileDialog.path;
					Song.chartPath = newPath.replace('\\', '/');
					reloadNotesDropdowns();
					showOutput('Chart saved successfully to: $newPath');

				}, null, function() showOutput('Error on saving chart!', true));
		}
	}
	
	inline function getCurChartSection()
	{
		return PlayState.SONG.notes != null ? PlayState.SONG.notes[curSec] : null;
	}

	function updateNotesRGB()
	{
		PlayState.SONG.disableNoteRGB = noRGBCheckBox.checked;

		for (note in notes)
		{
			if(note == null) continue;

			note.rgbShader.enabled = !noRGBCheckBox.checked;
			if(note.rgbShader.enabled)
			{
				var data = backend.NoteTypesConfig.loadNoteTypeData(note.noteType);
				if(data == null || data.length < 1) continue;

				for (line in data)
				{
					var prop:String = line.property.join('.');
					if(prop == 'rgbShader.enabled')
						note.rgbShader.enabled = line.value;
				}
			}
		}

		for (note in strumLineNotes)
			note.rgbShader.enabled = !noRGBCheckBox.checked;
	}

	function updateGridVisibility()
	{
		showLastGridButton.text.text = showPreviousSection	? '  Hide Last Section' :  '  Show Last Section';
		showNextGridButton.text.text = showNextSection		? '  Hide Next Section' :  '  Show Next Section';

		prevGridBg.visible = (curSec > 0 && showPreviousSection);
		nextGridBg.visible = (curSec < PlayState.SONG.notes.length - 1 && showNextSection);
		
		noteTypeLabelsButton.text.text = showNoteTypeLabels ? '  Hide Note Labels' : '  Show Note Labels';
		for (num => text in MetaNote.noteTypeTexts)
			text.visible = showNoteTypeLabels;
		softReloadNotes();
	}

	function adaptNotesToNewTimes(oldTimes:Array<Float>)
	{
		undoActions = [];
		setSongPlaying(false);
		var gridLerp:Float = FlxMath.bound((scrollY + FlxG.height/2 - gridBg.y) / gridBg.height, 0.000001, 0.999999);
		notes.sort(PlayState.sortByTime);
		_cacheSections();

		var noteSec:Int = 0;
		var oldNextSectionTime:Float = oldTimes[noteSec + 1];
		var oldCurSectionTime:Float = oldTimes[noteSec];
		var nextSectionTime:Float = cachedSectionTimes[noteSec + 1];
		var curSectionTime:Float = cachedSectionTimes[noteSec];

		for (num => note in notes)
		{
			if(note == null || note.strumTime <= 0) continue;

			while(noteSec + 2 < oldTimes.length && oldTimes[noteSec + 1] <= note.strumTime)
			{
				noteSec++;
				oldNextSectionTime = oldTimes[noteSec + 1];
				oldCurSectionTime = oldTimes[noteSec];
				nextSectionTime = cachedSectionTimes[noteSec + 1];
				curSectionTime = cachedSectionTimes[noteSec];

				if(noteSec + 1 >= cachedSectionTimes.length)
				{
					trace('failsafe, cancel early and delete notes after this');
					var changedSelected:Bool = false;
					for(i in num...notes.length)
					{
						var n = notes[num];
						if(n != null)
						{
							if(selectedNotes.contains(n))
							{
								selectedNotes.remove(n);
								changedSelected = true;
							}
							notes.remove(n);
							n.destroy();
						}
					}
					if(changedSelected) onSelectNote();
					loadSection();
					return;
				}
				//trace('changed section: $noteSec, $oldNextSectionTime, $oldCurSectionTime, $nextSectionTime, $curSectionTime');
			}

			var shouldBound:Bool = (note.strumTime >= oldCurSectionTime && note.strumTime < oldNextSectionTime);
			var strumTime:Float = note.strumTime;

			var ratio:Float = (nextSectionTime - curSectionTime) / (oldNextSectionTime - oldCurSectionTime);
			var adaptedStrumTime:Float = ((note.strumTime - oldCurSectionTime) * ratio) + curSectionTime;
			note.setStrumTime(adaptedStrumTime);
			if(shouldBound)
				note.setStrumTime(FlxMath.bound(note.strumTime, curSectionTime, nextSectionTime));

			positionNoteYOnTime(note, noteSec);
			note.updateSustainToStepCrochet(cachedSectionCrochets[noteSec] / 4);
		}
		
		for (event in events)
		{
			positionNoteYOnTime(event, findSectionAtTime(event.strumTime));
		}
		
		var time:Float = FlxMath.remapToRange(gridLerp, 0, 1, cachedSectionTimes[curSec], cachedSectionTimes[curSec + 1]);
		if(Math.isNaN(time))
		{
			time = 0;
			curSec = 0;
		}
		
		if(FlxG.sound.music != null && time >= FlxG.sound.music.length)
		{
			time = FlxG.sound.music.length - 1;
			curSec = PlayState.SONG.notes.length - 1;
		}
		FlxG.sound.music.time = time;
		Conductor.songPosition = time;
		forceDataUpdate = true;
		loadSection();
	}

	public function UIEvent(id:String, sender:Dynamic)
	{
		//trace(id, sender);
		switch(id)
		{
			case PsychUIButton.CLICK_EVENT, PsychUIDropDownMenu.CLICK_EVENT:
				ignoreClickForThisFrame = true;

			case PsychUIBox.CLICK_EVENT:
				ignoreClickForThisFrame = true;
				if(sender == upperBox) updateUpperBoxBg();

			case PsychUIBox.MINIMIZE_EVENT:
				if(sender == upperBox)
				{
					upperBox.bg.visible = !upperBox.isMinimized;
					updateUpperBoxBg();
				}

			case PsychUIBox.DROP_EVENT:
				chartEditorSave.data.mainBoxPosition = [mainBox.x, mainBox.y];
				chartEditorSave.data.infoBoxPosition = [infoBox.x, infoBox.y];
		}
	}

	function updateUpperBoxBg()
	{
		if(upperBox.selectedTab != null)
		{
			var menu = upperBox.selectedTab.menu;
			upperBox.bg.x = upperBox.x + upperBox.selectedIndex * (upperBox.width/upperBox.tabs.length);
			upperBox.bg.setGraphicSize(menu.width, menu.height + 21);
			upperBox.bg.updateHitbox();
		}
	}

	function openEditorPlayState()
	{
		if(FlxG.sound.music == null)
		{
			showOutput('Load a valid song to preview!', true);
			return;
		}
		setSongPlaying(false);
		chartEditorSave.flush(); //just in case a random crash happens before loading

		openSubState(new EditorPlayState(cast notes, allVoiceTracks.length > 0 ? allVoiceTracks : [vocals, opponentVocals]));
		upperBox.isMinimized = true;
		upperBox.visible = mainBox.visible = infoBox.visible = false;
	}

	function goToPlayState()
	{
		persistentUpdate = false;
		FlxG.mouse.visible = false;
		chartEditorSave.flush();

		setSongPlaying(false);
		updateChartData();
		StageData.loadDirectory(PlayState.SONG);
		LoadingState.loadAndSwitchState(new PlayState());
		ClientPrefs.toggleVolumeKeys(true);
	}
	
	override function openSubState(SubState:FlxSubState)
	{
		if(!persistentUpdate) setSongPlaying(false);
		super.openSubState(SubState);
	}

	override function closeSubState()
	{
		ClientPrefs.toggleVolumeKeys(true);
		super.closeSubState();
		upperBox.isMinimized = true;
		upperBox.visible = mainBox.visible = infoBox.visible = !uiHidden;
		upperBox.bg.visible = false;
		updateAudioVolume();
	}

	override function destroy()
	{
		for (trk in allVoiceTracks)
		{
			if (trk != null && trk != vocals && trk != opponentVocals)
			{
				trk.stop();
				FlxG.sound.list.remove(trk, true);
				trk.destroy();
			}
		}
		allVoiceTracks = [];
		lineVoices = [];
		FlxG.sound.list.remove(vocals, true);
		FlxG.sound.list.remove(opponentVocals, true);
		vocals.destroy();
		opponentVocals.destroy();

		Note.globalRgbShaders = [];
		backend.NoteTypesConfig.clearNoteTypesData();

		for (num => text in MetaNote.noteTypeTexts)
			text.destroy();

		MetaNote.noteTypeTexts = [];
		fileDialog.destroy();
		mainBoxPosition.put(); 
		infoBoxPosition.put(); 
		selectionStart.put();
		super.destroy();
	}

	function loadFileList(mainFolder:String, ?optionalList:String = null, ?fileTypes:Array<String> = null)
	{
		if(fileTypes == null) fileTypes = ['.json'];

		var fileList:Array<String> = [];
		if(optionalList != null)
		{
			for (file in Mods.mergeAllTextsNamed(optionalList))
			{
				file = file.trim();
				if(file.length > 0 && !fileList.contains(file))
					fileList.push(file);
			}
		}

		for (directory in Mods.directoriesWithFile(Paths.getSharedPath(), mainFolder))
		{
			for (file in FileSystem.readDirectory(directory))
			{
				var path = haxe.io.Path.join([directory, file.trim()]);
				if (!FileSystem.isDirectory(path) && !file.startsWith('readme.'))
				{
					for (fileType in fileTypes)
					{
						var fileToCheck:String = file.substr(0, file.length - fileType.length);
						if(fileToCheck.length > 0 && path.endsWith(fileType) && !fileList.contains(fileToCheck))
						{
							fileList.push(fileToCheck);
							break;
						}
					}
				}
			}
		}
		return fileList;
	}
	
	function loadCharacterFile(char:String):CharacterFile
	{
		if(char != null)
		{
			try
			{
				var path:String = Paths.getPath('characters/' + char + '.json', TEXT);
				#if MODS_ALLOWED
				var unparsedJson = File.getContent(path);
				#else
				var unparsedJson = Assets.getText(path);
				#end
				return cast Json.parse(unparsedJson);
			}
			catch (e:Dynamic) {}
		}
		return null;
	}
	
	var overwriteSavedSomething:Bool = false;
	function overwriteCheck(savePath:String, overwriteName:String, saveData:String, continueFunc:Void->Void = null, ?continueOnCancel:Bool = false)
	{
		if(FileSystem.exists(savePath))
		{
			openSubState(new Prompt('Overwrite: "$overwriteName"?', function()
			{
				overwriteSavedSomething = true;
				File.saveContent(savePath, saveData);
				if(continueFunc != null) continueFunc();
			},
			continueOnCancel ? (function() if(continueFunc != null) continueFunc()) : null));
		}
		else
		{
			overwriteSavedSomething = true;
			File.saveContent(savePath, saveData);
			if(continueFunc != null) continueFunc();
		}
	}

	// Undo/Redo stuff
	var undoActions:Array<UndoStruct> = [];
	var currentUndo:Int = 0;
	function addUndoAction(action:UndoAction, data:Dynamic)
	{
		function destroyFromArr(arr:Array<MetaNote>)
		{
			if(arr == null || arr.length < 1) return;

			for (note in arr)
				if(note != null)
					note.destroy();
		}

		//trace('pushed action: $action');
		if(currentUndo > 0) undoActions = undoActions.slice(currentUndo);
		currentUndo = 0;
		undoActions.insert(0, {action: action, data: data});
		while(undoActions.length > 50)
		{
			var lastAction:UndoStruct = undoActions.pop();
			if(lastAction != null)
			{
				switch(lastAction.action)
				{
					case DELETE_NOTE:
						destroyFromArr(lastAction.data.notes);
						destroyFromArr(lastAction.data.events);
					case MOVE_NOTE:
						destroyFromArr(lastAction.data.originalNotes);
						destroyFromArr(lastAction.data.originalEvents);
					case EDIT_EVENT:
						destroyFromArr(lastAction.data.removedEvents);
					default:
				}
			}
		}
	}

	function undo()
	{
		if(isMovingNotes || currentUndo >= undoActions.length)
		{
			FlxG.sound.play(Paths.sound('cancelMenu'), 0.4);
			return;
		}

		var action:UndoStruct = undoActions[currentUndo];
		switch(action.action)
		{
			case ADD_NOTE:
				actionRemoveNotes(action.data.notes, action.data.events);

			case DELETE_NOTE:
				actionPushNotes(action.data.notes, action.data.events);

			case MOVE_NOTE:
				actionRemoveNotes(action.data.movedNotes, action.data.movedEvents);
				actionPushNotes(action.data.originalNotes, action.data.originalEvents);
				onSelectNote();

			case SELECT_NOTE:
				resetSelectedNotes();
				selectedNotes = action.data.old;
				if(lockedEvents) selectedNotes = selectedNotes.filter((note:MetaNote) -> !note.isEvent);
				onSelectNote();

			case EDIT_EVENT:
				var items:Array<Dynamic> = action.data.items;
				if(items != null)
				{
					for (it in items)
					{
						var ev:EventMetaNote = it.event;
						if(ev != null)
							setEventSubEvents(ev, cloneSubEvents(it.oldEvents));
					}
				}
				var rem:Array<EventMetaNote> = action.data.removedEvents;
				if(rem != null && rem.length > 0)
				{
					for (ev in rem)
						if(ev != null && !events.contains(ev))
							events.push(ev);
					events.sort(PlayState.sortByTime);
					softReloadNotes();
				}
				updateSelectedEventText();
		}
		showOutput('Undo #${currentUndo+1}: ${action.action}');
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
		currentUndo++;
	}
	function redo()
	{
		if(isMovingNotes || currentUndo < 1)
		{
			FlxG.sound.play(Paths.sound('cancelMenu'), 0.4);
			return;
		}

		currentUndo--;
		var action:UndoStruct = undoActions[currentUndo];
		switch(action.action)
		{
			case ADD_NOTE:
				actionPushNotes(action.data.notes, action.data.events);

			case DELETE_NOTE:
				actionRemoveNotes(action.data.notes, action.data.events);

			case MOVE_NOTE:
				actionRemoveNotes(action.data.originalNotes, action.data.originalEvents);
				actionPushNotes(action.data.movedNotes, action.data.movedEvents);
				onSelectNote();

			case SELECT_NOTE:
				resetSelectedNotes();
				selectedNotes = action.data.current;
				if(lockedEvents) selectedNotes = selectedNotes.filter((note:MetaNote) -> !note.isEvent);
				onSelectNote();
				
			case EDIT_EVENT:
				var items:Array<Dynamic> = action.data.items;
				if(items != null)
				{
					for (it in items)
					{
						var ev:EventMetaNote = it.event;
						if(ev != null)
							setEventSubEvents(ev, cloneSubEvents(it.newEvents));
					}
				}
				var rem:Array<EventMetaNote> = action.data.removedEvents;
				if(rem != null && rem.length > 0)
				{
					for (ev in rem)
					{
						events.remove(ev);
						selectedNotes.remove(ev);
					}
					softReloadNotes();
				}
				updateSelectedEventText();
		}
		showOutput('Redo #${currentUndo+1}: ${action.action}');
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
	}

	function actionPushNotes(dataNotes:Array<MetaNote>, dataEvents:Array<EventMetaNote>)
	{
		resetSelectedNotes();
		if(dataNotes != null && dataNotes.length > 0)
		{
			for (note in dataNotes)
			{
				if(note != null)
				{
					notes.push(note);
					selectedNotes.push(note);
					note.songData[0] = note.strumTime;
					note.songData[1] = note.chartNoteData;
				}
			}
			notes.sort(PlayState.sortByTime);
		}
		if(dataEvents != null && dataEvents.length > 0)
		{
			for (event in dataEvents)
			{
				if(event != null)
				{
					events.push(event);
					selectedNotes.push(event);
					event.songData[0] = event.strumTime;
				}
			}
			events.sort(PlayState.sortByTime);
		}
		softReloadNotes();
	}

	function actionRemoveNotes(dataNotes:Array<MetaNote>, dataEvents:Array<EventMetaNote>)
	{
		if(dataNotes != null && dataNotes.length > 0)
		{
			for (note in dataNotes)
			{
				if(note != null)
				{
					notes.remove(note);
					selectedNotes.remove(note);

					if(note.exists)
					{
						note.colorTransform.redMultiplier = note.colorTransform.greenMultiplier = note.colorTransform.blueMultiplier = 1;
						if(note.animation.curAnim != null) note.animation.curAnim.curFrame = 0;
					}
				}

			}
		}
		if(dataEvents != null && dataEvents.length > 0)
		{
			for (event in dataEvents)
			{
				if(event != null)
				{
					trace(events.remove(event));
					selectedNotes.remove(event);

					if(event.exists)
					{
						event.colorTransform.redMultiplier = event.colorTransform.greenMultiplier = event.colorTransform.blueMultiplier = 1;
						if(event.animation.curAnim != null) event.animation.curAnim.curFrame = 0;
					}
				}
			}
		}
		softReloadNotes();
	}

	function actionReplaceNotes(oldNote:MetaNote, newNote:MetaNote)
	{
		for (act in undoActions)
		{
			if(act.action == EDIT_EVENT) continue;
			for (field in Reflect.fields(act.data))
			{
				var raw:Dynamic = Reflect.field(act.data, field);
				if(!Std.isOfType(raw, Array)) continue;
				var fld:Array<MetaNote> = cast raw;
				if(fld != null && fld.length > 0)
					for (num => actNote in fld)
						if(actNote == oldNote)
							fld[num] = newNote;
			}
		}
	}

	function updateCamTargetList():Void
	{
		if(camTargetDropDown == null || PlayState.SONG == null) return;
		var items:Array<String> = ['Auto'];
		var list = PlayState.SONG.strumLines;
		var count:Int = (list != null && list.length >= 2) ? list.length : 2;
		for (i in 0...count)
		{
			var ch:String = (list != null && list[i] != null && list[i].characters != null && list[i].characters.length > 0)
				? list[i].characters[0] : (i == 0 ? PlayState.SONG.player2 : PlayState.SONG.player1);
			items.push('L${i + 1}: $ch');
		}
		camTargetDropDown.list = items;

		var sec = getCurChartSection();
		camTargetDropDown.selectedIndex = (sec != null && sec.cameraTarget != null && sec.cameraTarget + 1 < items.length)
			? (sec.cameraTarget + 1) : 0;
	}

	// Ported from the old chart editor
	var wavData:Array<Array<Array<Float>>> = [[[0], [0]], [[0], [0]]];
	var _waveRect:Rectangle = new Rectangle();
	function drawWaveformStrip(sound:FlxSound, startX:Int, stripWidth:Int, height:Int, color:FlxColor):Void
	{
		#if (lime_cffi && !macro)
		@:privateAccess
		if (sound == null || sound._sound == null || sound._sound.__buffer == null) return;

		wavData[0][0].resize(0);
		wavData[0][1].resize(0);
		wavData[1][0].resize(0);
		wavData[1][1].resize(0);

		@:privateAccess
		var buffer = sound._sound.__buffer;
		wavData = waveformData(buffer, cachedSectionTimes[curSec] - Conductor.offset, cachedSectionTimes[curSec + 1] - Conductor.offset, 1, wavData, height);

		var hSize = Std.int(stripWidth / 2);
		var leftLength = wavData[0][0].length > wavData[0][1].length ? wavData[0][0].length : wavData[0][1].length;
		var rightLength = wavData[1][0].length > wavData[1][1].length ? wavData[1][0].length : wavData[1][1].length;
		var length = leftLength > rightLength ? leftLength : rightLength;
		var scale = stripWidth / 1.12;

		waveformSprite.pixels.lock();
		for (index in 0...length)
		{
			var lmin = FlxMath.bound((index < wavData[0][0].length ? wavData[0][0][index] : 0) * scale, -hSize, hSize) / 2;
			var lmax = FlxMath.bound((index < wavData[0][1].length ? wavData[0][1][index] : 0) * scale, -hSize, hSize) / 2;
			var rmin = FlxMath.bound((index < wavData[1][0].length ? wavData[1][0][index] : 0) * scale, -hSize, hSize) / 2;
			var rmax = FlxMath.bound((index < wavData[1][1].length ? wavData[1][1][index] : 0) * scale, -hSize, hSize) / 2;

			_waveRect.setTo(startX + hSize - (lmin + rmin), index, (lmin + rmin) + (lmax + rmax), 1);
			waveformSprite.pixels.fillRect(_waveRect, color);
		}
		waveformSprite.pixels.unlock();
		#end
	}

	function updateWaveform()
	{
		#if (lime_cffi && !macro)
		if(curSec < 0 || curSec >= cachedSectionTimes.length || !waveformEnabled)
		{
			waveformSprite.visible = false;
			return;
		}

		waveformSprite.visible = true;
		waveformSprite.y = gridBg.y;
		var width:Int = Std.int(GRID_SIZE * GRID_COLUMNS_PER_PLAYER * GRID_PLAYERS);
		var height:Int = Std.int(gridBg.height);
		if((Std.int(waveformSprite.width) != width || Std.int(waveformSprite.height) != height) && waveformSprite.pixels != null)
		{
			waveformSprite.pixels.dispose();
			waveformSprite.pixels.disposeImage();
			waveformSprite.makeGraphic(width, height, 0x00FFFFFF, true);
		}
		_waveRect.setTo(0, 0, width, height);
		waveformSprite.pixels.fillRect(_waveRect, 0x00FFFFFF);

		if(waveformTarget == PER_LINE)
		{
			waveformSprite.color = FlxColor.WHITE;
			var colW:Int = Std.int(GRID_SIZE * GRID_COLUMNS_PER_PLAYER);
			for (gridIdx in 0...GRID_PLAYERS)
			{
				var lineID:Int = gridToLineID(gridIdx);
				var snd:FlxSound = (lineID < lineVoices.length) ? lineVoices[lineID] : null;
				if(snd == null) continue;
				var col:FlxColor = (gridIdx < lineColors.length) ? lineColors[gridIdx] : FlxColor.WHITE;
				col.alpha = 255;
				drawWaveformStrip(snd, gridIdx * colW, colW, height, col);
			}
			return;
		}

		var hex:String = (chartEditorSave.data.waveformColor != null) ? chartEditorSave.data.waveformColor : '0000FF';
		waveformSprite.color = CoolUtil.colorFromString(hex);

		var sound:FlxSound = switch(waveformTarget)
		{
			case INST: FlxG.sound.music;
			case PLAYER: vocals;
			case OPPONENT: opponentVocals;
			case CUSTOM: (waveformVoiceIndex >= 0 && waveformVoiceIndex < allVoiceTracks.length) ? allVoiceTracks[waveformVoiceIndex] : null;
			default: null;
		}
		drawWaveformStrip(sound, 0, width, height, FlxColor.WHITE);
		#else
		waveformSprite.visible = false;
		#end
	}

	function waveformData(buffer:AudioBuffer, time:Float, endTime:Float, multiply:Float = 1, ?array:Array<Array<Array<Float>>>, ?steps:Float):Array<Array<Array<Float>>>
	{
		#if (lime_cffi && !macro)
		if (buffer == null || buffer.data == null) return [[[0], [0]], [[0], [0]]];

		var data = buffer.data;
		var khz:Float = (buffer.sampleRate / 1000);
		var channels:Int = buffer.channels;
		var bytesPerFrame:Int = channels * 2;
		var totalSamples:Int = Std.int(data.length / bytesPerFrame);

		var index:Int = Std.int(time * khz);
		var samples:Float = ((endTime - time) * khz);
		if (steps == null) steps = 1280;

		var samplesPerRow:Float = samples / steps;
		var gotIndex:Int = 0;

		var lmin:Float = 0;
		var lmax:Float = 0;
		var rmin:Float = 0;
		var rmax:Float = 0;
		var rows:Float = 0;

		if (array == null) array = [[[0], [0]], [[0], [0]]];

		while (index < totalSamples)
		{
			if (index >= 0)
			{
				var pos:Int = index * bytesPerFrame;
				var byte:Int = data[pos] | (data[pos + 1] << 8);
				if (byte > 32767) byte -= 65536;
				var sample:Float = byte / 32768.0;

				if (sample > 0)
				{
					if (sample > lmax) lmax = sample;
				}
				else if (sample < 0)
				{
					if (sample < lmin) lmin = sample;
				}

				if (channels >= 2)
				{
					byte = data[pos + 2] | (data[pos + 3] << 8);
					if (byte > 32767) byte -= 65536;
					sample = byte / 32768.0;

					if (sample > 0)
					{
						if (sample > rmax) rmax = sample;
					}
					else if (sample < 0)
					{
						if (sample < rmin) rmin = sample;
					}
				}
			}

			while (samplesPerRow > 0 && rows >= samplesPerRow)
			{
				rows -= samplesPerRow;
				gotIndex++;

				var lRMin:Float = Math.abs(lmin) * multiply;
				var lRMax:Float = lmax * multiply;
				var rRMin:Float = Math.abs(rmin) * multiply;
				var rRMax:Float = rmax * multiply;

				if (gotIndex > array[0][0].length) array[0][0].push(lRMin);
				else array[0][0][gotIndex - 1] += lRMin;

				if (gotIndex > array[0][1].length) array[0][1].push(lRMax);
				else array[0][1][gotIndex - 1] += lRMax;

				if (channels >= 2)
				{
					if (gotIndex > array[1][0].length) array[1][0].push(rRMin);
					else array[1][0][gotIndex - 1] += rRMin;

					if (gotIndex > array[1][1].length) array[1][1].push(rRMax);
					else array[1][1][gotIndex - 1] += rRMax;
				}
				else
				{
					if (gotIndex > array[1][0].length) array[1][0].push(lRMin);
					else array[1][0][gotIndex - 1] += lRMin;

					if (gotIndex > array[1][1].length) array[1][1].push(lRMax);
					else array[1][1][gotIndex - 1] += lRMax;
				}

				lmin = lmax = rmin = rmax = 0;
			}

			index++;
			rows++;
			if (gotIndex > steps) break;
		}

		return array;
		#else
		return [[[0], [0]], [[0], [0]]];
		#end
	}
}
