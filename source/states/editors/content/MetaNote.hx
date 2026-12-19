package states.editors.content;

import objects.Note;
import shaders.RGBPalette;
import flixel.util.FlxDestroyUtil;

class MetaNote extends Note
{
	public static var noteTypeTexts:Map<Int, FlxText> = [];
	public var isEvent:Bool = false;
	public var songData:Array<Dynamic>;
	public var sustainSprite:FlxSprite;
	public var chartY:Float = 0;
	public var chartNoteData:Int = 0;

	public function new(time:Float, data:Int, songData:Array<Dynamic>)
	{
		super(time, data, null, false, true);
		this.songData = songData;
		this.strumTime = time;
		this.chartNoteData = (data >= 0 && songData != null && songData.length > 1) ? Std.int(songData[1]) : data;
	}

	public function changeNoteData(v:Int)
	{
		this.chartNoteData = v;
		this.songData[1] = v;
		this.noteData = v % ChartingState.GRID_COLUMNS_PER_PLAYER;

		var lineID:Int = (v < ChartingState.GRID_COLUMNS_PER_PLAYER) ? 1 : (v < ChartingState.GRID_COLUMNS_PER_PLAYER * 2 ? 0 : Std.int(v / ChartingState.GRID_COLUMNS_PER_PLAYER));
		this.mustPress = (PlayState.SONG != null && PlayState.SONG.strumLines != null && PlayState.SONG.strumLines[lineID] != null)
			? (PlayState.SONG.strumLines[lineID].type == 1)
			: (v < ChartingState.GRID_COLUMNS_PER_PLAYER);

		var animName:String = Note.colArray[this.noteData % Note.colArray.length] + 'Scroll';
		if(!animation.exists(animName))
		{
			if(!PlayState.isPixelStage)
				loadNoteAnims();
			else
				loadPixelNoteAnims();
		}

		if(rgbShader != null && Note.globalRgbShaders.contains(rgbShader.parent))
			rgbShader = new RGBShaderReference(this, Note.initializeGlobalRGBShader(noteData));

		animation.play(animName);
		updateHitbox();
		if(width > height)
			setGraphicSize(ChartingState.GRID_SIZE);
		else
			setGraphicSize(0, ChartingState.GRID_SIZE);

		updateHitbox();
	}

	public function setStrumTime(v:Float)
	{
		this.songData[0] = v;
		this.strumTime = v;
	}

	var _lastZoom:Float = -1;
	var _lastStepCrochet:Float = -1;
	public function setSustainLength(v:Float, stepCrochet:Float, zoom:Float = 1)
	{
		_lastZoom = zoom;
		_lastStepCrochet = stepCrochet;
		var halfStep:Float = stepCrochet * 0.5;
		if(halfStep > 0) v = Math.round(v / halfStep) * halfStep;
		songData[2] = sustainLength = Math.max(Math.min(v, stepCrochet * 128), 0);

		if(sustainLength > 0)
		{
			if(sustainSprite == null)
			{
				sustainSprite = new FlxSprite().makeGraphic(1, 1, FlxColor.WHITE);
				sustainSprite.scrollFactor.x = 1;
			}
			sustainSprite.setGraphicSize(8, Math.max(ChartingState.GRID_SIZE / 4, (Math.round((sustainLength * ChartingState.GRID_SIZE + ChartingState.GRID_SIZE) / stepCrochet) * zoom) - ChartingState.GRID_SIZE / 2));
			sustainSprite.updateHitbox();
		}
	}

	public var hasSustain(get, never):Bool;
	function get_hasSustain() return (!isEvent && sustainLength > 0);

	public function updateSustainToZoom(stepCrochet:Float, zoom:Float = 1)
	{
		if(_lastZoom == zoom && _lastStepCrochet == stepCrochet) return;
		setSustainLength(sustainLength, stepCrochet, zoom);
	}

	public function updateSustainToStepCrochet(stepCrochet:Float)
	{
		if(_lastZoom < 0) return;
		setSustainLength(sustainLength, stepCrochet, _lastZoom);
	}

	var _noteTypeText:FlxText;
	public function findNoteTypeText(num:Int)
	{
		var txt:FlxText = null;
		if(num != 0)
		{
			if(!noteTypeTexts.exists(num))
			{
				txt = new FlxText(0, 0, ChartingState.GRID_SIZE, (num > 0) ? Std.string(num) : '?', 16);
				txt.autoSize = false;
				txt.alignment = CENTER;
				txt.borderStyle = SHADOW;
				txt.shadowOffset.set(2, 2);
				txt.borderColor = FlxColor.BLACK;
				txt.scrollFactor.x = 1;
				noteTypeTexts.set(num, txt);
			}
			else txt = noteTypeTexts.get(num);
		}
		return (_noteTypeText = txt);
	}

	override function draw()
	{
		if(sustainSprite != null && sustainSprite.exists && sustainSprite.visible && sustainLength > 0)
		{
			sustainSprite.x = this.x + this.width / 2 - sustainSprite.width / 2;
			sustainSprite.y = this.y + this.height / 2;
			sustainSprite.alpha = this.alpha;
			sustainSprite.draw();
		}
		super.draw();

		if(_noteTypeText != null && _noteTypeText.exists && _noteTypeText.visible)
		{
			_noteTypeText.x = this.x + this.width / 2 - _noteTypeText.width / 2;
			_noteTypeText.y = this.y + this.height / 2 - _noteTypeText.height / 2;
			_noteTypeText.alpha = this.alpha;
			_noteTypeText.draw();
		}
	}

	override function destroy()
	{
		sustainSprite = FlxDestroyUtil.destroy(sustainSprite);
		super.destroy();
	}
}

class EventMetaNote extends MetaNote
{
	public var eventText:FlxText;
	public var selectedSubEvent:Int = -1;
	public var events:Array<Array<String>>;

	public function new(time:Float, eventData:Dynamic)
	{
		super(time, -1, eventData);
		this.isEvent = true;
		events = eventData[1];

		loadGraphic(Paths.image('editors/eventIcon'));
		setGraphicSize(ChartingState.GRID_SIZE);
		updateHitbox();

		eventText = new FlxText(0, 0, 400, '', 12);
		eventText.setFormat(Paths.font('vcr.ttf'), 12, FlxColor.WHITE, RIGHT, OUTLINE_FAST, FlxColor.BLACK);
		eventText.borderSize = 1;
		eventText.scrollFactor.x = 1;
		updateEventText();
	}

	override function draw()
	{
		if(eventText != null && eventText.exists && eventText.visible)
		{
			eventText.y = this.y + this.height / 2 - eventText.height / 2;
			eventText.alpha = this.alpha;
			eventText.draw();
		}
		super.draw();
	}

	override function setSustainLength(v:Float, stepCrochet:Float, zoom:Float = 1) {}

	public function updateEventText()
	{
		var myTime:Int = Math.floor(this.strumTime);
		if(events == null || events.length == 0)
		{
			eventText.text = 'ERROR FAILSAFE';
			return;
		}

		if(events.length == 1)
		{
			var ev = events[0];
			var name:String = (ev[0] != null && ev[0].length > 0) ? ev[0] : '(Empty)';
			var v1:String = (ev[1] != null) ? ev[1] : '';
			var v2:String = (ev[2] != null) ? ev[2] : '';
			var vals:String = (v1.length > 0 || v2.length > 0) ? '\nV1: $v1 | V2: $v2' : '';
			eventText.text = '$name ($myTime ms)$vals';
		}
		else
		{
			var maxShow:Int = 6;
			var total:Int = events.length;
			var startIdx:Int = 0;
			if(total > maxShow && selectedSubEvent >= 0)
			{
				var s:Int = selectedSubEvent - Std.int(maxShow / 2);
				if(s < 0) s = 0;
				if(s > total - maxShow) s = total - maxShow;
				startIdx = s;
			}
			var endIdx:Int = (startIdx + maxShow < total) ? (startIdx + maxShow) : total;

			var lines:Array<String> = ['[$total Events] ($myTime ms)'];
			if(startIdx > 0) lines.push('... +$startIdx above');
			for (i in startIdx...endIdx)
			{
				var ev = events[i];
				var name:String = (ev[0] != null && ev[0].length > 0) ? ev[0] : '(Empty)';
				var v1:String = (ev[1] != null) ? ev[1] : '';
				var v2:String = (ev[2] != null) ? ev[2] : '';
				var marker:String = (i == selectedSubEvent) ? '> ' : '';
				var vals:String = '';
				if(v1.length > 0 && v2.length > 0) vals = ' ($v1 | $v2)';
				else if(v1.length > 0) vals = ' ($v1)';
				else if(v2.length > 0) vals = ' (| $v2)';
				lines.push('$marker${i + 1}. $name$vals');
			}
			if(endIdx < total) lines.push('... +${total - endIdx} more');
			eventText.text = lines.join('\n');
		}
	}

	override function destroy()
	{
		eventText = FlxDestroyUtil.destroy(eventText);
		super.destroy();
	}
}