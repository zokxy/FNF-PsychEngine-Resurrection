package backend;

import backend.Song;
import objects.Note;

typedef BPMChangeEvent =
{
	var stepTime:Int;
	var songTime:Float;
	var bpm:Float;
	@:optional var stepCrochet:Float;
}

class Conductor
{
	public static var bpm(default, set):Float = 100;
	public static var crochet:Float = ((60 / bpm) * 1000); // beats in milliseconds
	public static var stepCrochet:Float = crochet / 4; // steps in milliseconds
	public static var songPosition:Float = 0;
	public static var offset:Float = 0;

	//public static var safeFrames:Int = 10;
	public static var safeZoneOffset:Float = 0; // is calculated in create(), is safeFrames in milliseconds

	public static var bpmChangeMap:Array<BPMChangeEvent> = [];

	public static function judgeNote(arr:Array<Rating>, diff:Float=0):Rating // die
	{
		var data:Array<Rating> = arr;
		for(i in 0...data.length-1) //skips last window (Shit)
			if (diff <= data[i].hitWindow)
				return data[i];

		return data[data.length - 1];
	}

	public static function getCrotchetAtTime(time:Float){
		var lastChange = getBPMFromSeconds(time);
		return lastChange.stepCrochet*4;
	}

	static var _defaultBPMEvent:BPMChangeEvent = {stepTime: 0, songTime: 0, bpm: 100, stepCrochet: 0};

	static inline function getDefaultBPMEvent():BPMChangeEvent
	{
		var e = _defaultBPMEvent;
		if (e.bpm != bpm || e.stepCrochet != stepCrochet)
			_defaultBPMEvent = e = {stepTime: 0, songTime: 0, bpm: bpm, stepCrochet: stepCrochet};
		return e;
	}

	public static function getBPMFromSeconds(time:Float):BPMChangeEvent
	{
		var map = Conductor.bpmChangeMap;
		var len:Int = map.length;
		if (len == 0) return getDefaultBPMEvent();

		var lo:Int = 0;
		var hi:Int = len - 1;
		var found:Int = -1;
		while (lo <= hi)
		{
			var mid:Int = (lo + hi) >> 1;
			if (time >= map[mid].songTime)
			{
				found = mid;
				lo = mid + 1;
			}
			else
				hi = mid - 1;
		}
		return found >= 0 ? map[found] : getDefaultBPMEvent();
	}

	public static function getBPMFromStep(step:Float):BPMChangeEvent
	{
		var map = Conductor.bpmChangeMap;
		var len:Int = map.length;
		if (len == 0) return getDefaultBPMEvent();

		var lo:Int = 0;
		var hi:Int = len - 1;
		var found:Int = -1;
		while (lo <= hi)
		{
			var mid:Int = (lo + hi) >> 1;
			if (map[mid].stepTime <= step)
			{
				found = mid;
				lo = mid + 1;
			}
			else
				hi = mid - 1;
		}
		return found >= 0 ? map[found] : getDefaultBPMEvent();
	}

	public static function beatToSeconds(beat:Float): Float{
		var step = beat * 4;
		var lastChange = getBPMFromStep(step);
		return lastChange.songTime + ((step - lastChange.stepTime) / (lastChange.bpm / 60)/4) * 1000; // TODO: make less shit and take BPM into account PROPERLY
	}

	public static function getStep(time:Float){
		var lastChange = getBPMFromSeconds(time);
		return lastChange.stepTime + (time - lastChange.songTime) / lastChange.stepCrochet;
	}

	public static function getStepRounded(time:Float){
		var lastChange = getBPMFromSeconds(time);
		return lastChange.stepTime + Math.floor(time - lastChange.songTime) / lastChange.stepCrochet;
	}

	public static function getBeat(time:Float){
		return getStep(time)/4;
	}

	public static function getBeatRounded(time:Float):Int{
		return Math.floor(getStepRounded(time)/4);
	}

	public static function mapBPMChanges(song:SwagSong)
	{
		bpmChangeMap = [];

		var curBPM:Float = song.bpm;
		var totalSteps:Int = 0;
		var totalPos:Float = 0;
		for (i in 0...song.notes.length)
		{
			if(song.notes[i].changeBPM && song.notes[i].bpm != curBPM)
			{
				curBPM = song.notes[i].bpm;
				var event:BPMChangeEvent = {
					stepTime: totalSteps,
					songTime: totalPos,
					bpm: curBPM,
					stepCrochet: calculateCrochet(curBPM)/4
				};
				bpmChangeMap.push(event);
			}

			var deltaSteps:Int = Math.round(getSectionBeats(song, i) * 4);
			totalSteps += deltaSteps;
			totalPos += ((60 / curBPM) * 1000 / 4) * deltaSteps;
		}
		#if debug
		trace("new BPM map BUDDY " + bpmChangeMap);
		#end
	}

	static function getSectionBeats(song:SwagSong, section:Int)
	{
		var val:Null<Float> = null;
		if(song.notes[section] != null) val = song.notes[section].sectionBeats;
		return val != null ? val : 4;
	}

	inline public static function calculateCrochet(bpm:Float){
		return (60/bpm)*1000;
	}

	public static function set_bpm(newBPM:Float):Float {
		bpm = newBPM;
		crochet = calculateCrochet(bpm);
		stepCrochet = crochet / 4;

		return bpm = newBPM;
	}
}