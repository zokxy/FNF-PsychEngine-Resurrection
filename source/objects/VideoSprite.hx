package objects;

import flixel.addons.display.FlxPieDial;

#if hxvlc
import hxvlc.flixel.FlxVideoSprite;
#end

class VideoSprite extends FlxSpriteGroup
{
	#if VIDEOS_ALLOWED
	public var finishCallback:Void->Void = null;
	public var onSkip:Void->Void = null;

	final _timeToSkip:Float = 1;
	public var holdingTime:Float = 0;
	public var videoSprite:FlxVideoSprite;
	public var skipSprite:FlxPieDial;
	public var cover:FlxSprite;
	public var canSkip(default, set):Bool = false;

	private var videoName:String;
	public var waiting:Bool = false;
	public var noAudio:Bool = false;
	public var isReady:Bool = false;
	var _preloading:Bool = false;
	var _pendingPause:Bool = false;
	var _lastHoldingTime:Float = -1;

	public function new(videoName:String, isWaiting:Bool, canSkip:Bool = false, shouldLoop:Dynamic = false, noAudio:Bool = false, preload:Bool = false)
	{
		super();

		this.videoName = videoName;
		this.noAudio = noAudio;
		this._preloading = preload;
		scrollFactor.set();
		cameras = [FlxG.cameras.list[FlxG.cameras.list.length - 1]];

		waiting = isWaiting;
		if (!waiting)
		{
			cover = new FlxSprite().makeGraphic(1, 1, FlxColor.BLACK);
			cover.scale.set(FlxG.width + 100, FlxG.height + 100);
			cover.updateHitbox();
			cover.screenCenter();
			cover.scrollFactor.set();
			cover.active = false;
			add(cover);
		}

		videoSprite = new FlxVideoSprite();
		videoSprite.antialiasing = ClientPrefs.data.antialiasing;
		add(videoSprite);
		if (canSkip) this.canSkip = true;

		if (shouldLoop != true) videoSprite.bitmap.onEndReached.add(finishVideo);

		if(videoSprite.bitmap!=null)
		{
			if(shouldLoop!=true) videoSprite.bitmap.onEndReached.add(finishVideo);

			videoSprite.bitmap.onFormatSetup.add(function()
			{
				if(alreadyDestroyed || videoSprite==null) return;
				videoSprite.setGraphicSize(FlxG.width);
				videoSprite.updateHitbox();
				if(videoSprite.height>FlxG.height)
				{
					videoSprite.setGraphicSize(0,FlxG.height);
					videoSprite.updateHitbox();
				}
				videoSprite.screenCenter();
			});

			videoSprite.bitmap.onPlaying.add(function()
			{
				if(alreadyDestroyed || videoSprite==null) return;
				isReady=true;
				if(_preloading) _pendingPause=true;
			});
		}

		var options:Array<String> = ['avcodec-fast', 'file-caching=100', 'drop-late-frames'];
		if (shouldLoop == true) options.push('input-repeat=65545');
		if (noAudio) options.push('no-audio');

		videoSprite.load(videoName, options);
		if (preload)
		{
			visible = false;
			if (videoSprite.bitmap != null) videoSprite.bitmap.volume = 0;
			videoSprite.play();
		}
	}

	public function activate():Void
	{
		visible = true;
		_pendingPause = false;
		if (videoSprite == null) return;

		if (videoSprite.bitmap != null)
			videoSprite.bitmap.volume = (noAudio || FlxG.sound.muted) ? 0 : Std.int(FlxG.sound.volume * 100);

		if (isReady)
		{
			_preloading = false;
			if (videoSprite.bitmap != null) videoSprite.bitmap.time = 0;
			videoSprite.resume();
		}
		else if (_preloading)
			_preloading = false;
		else
			videoSprite.play();
	}

	var alreadyDestroyed:Bool = false;
	override function destroy()
	{
		if (alreadyDestroyed) return;
		alreadyDestroyed = true;

		if (videoSprite != null)
		{
			if (videoSprite.bitmap != null)
			{
				videoSprite.bitmap.onEndReached.removeAll();
				videoSprite.bitmap.onFormatSetup.removeAll();
				videoSprite.bitmap.onPlaying.removeAll();
			}
			videoSprite.stop();
		}

		if (cover != null)
		{
			remove(cover, true);
			cover.destroy();
			cover = null;
		}

		finishCallback = null;
		onSkip = null;

		if(FlxG.state!=null)
		{
			if(FlxG.state.members!=null && FlxG.state.members.contains(this))
				FlxG.state.remove(this,true);

			if(FlxG.state.subState!=null && FlxG.state.subState.members!=null && FlxG.state.subState.members.contains(this))
				FlxG.state.subState.remove(this,true);
		}
		super.destroy();
		videoSprite=null;
	}

	function finishVideo()
	{
		if (!alreadyDestroyed)
		{
			var cb = finishCallback;
			finishCallback = null;
			if (cb != null) cb();
			destroy();
		}
	}

	override function update(elapsed:Float)
	{
		if (_pendingPause)
		{
			_pendingPause = false;
			_preloading = false;
			if (videoSprite != null)
			{
				videoSprite.pause();
				if (videoSprite.bitmap != null) videoSprite.bitmap.time = 0;
			}
		}

		if (canSkip && visible)
		{
			if (Controls.instance.pressed('accept'))
				holdingTime = Math.min(_timeToSkip, holdingTime + elapsed);
			else if (holdingTime > 0)
				holdingTime = Math.max(0, FlxMath.lerp(holdingTime, -0.1, FlxMath.bound(elapsed * 3, 0, 1)));

			if (holdingTime != _lastHoldingTime)
			{
				_lastHoldingTime = holdingTime;
				updateSkipAlpha();
			}

			if (holdingTime >= _timeToSkip)
			{
				if (onSkip != null) onSkip();
				finishCallback = null;
				finishVideo();
				return;
			}
		}
		super.update(elapsed);
	}

	function set_canSkip(newValue:Bool)
	{
		canSkip = newValue;
		if (canSkip)
		{
			if (skipSprite == null)
			{
				skipSprite = new FlxPieDial(0, 0, 40, FlxColor.WHITE, 40, true, 24);
				skipSprite.replaceColor(FlxColor.BLACK, FlxColor.TRANSPARENT);
				skipSprite.x = FlxG.width - (skipSprite.width + 80);
				skipSprite.y = FlxG.height - (skipSprite.height + 72);
				skipSprite.amount = 0;
				skipSprite.alpha = 0;
				add(skipSprite);
			}
		}
		else if (skipSprite != null)
		{
			remove(skipSprite, true);
			skipSprite.destroy();
			skipSprite = null;
		}
		return canSkip;
	}

	function updateSkipAlpha()
	{
		if (skipSprite == null) return;

		skipSprite.amount = FlxMath.bound((holdingTime / _timeToSkip) * 1.025, 0, 1);
		skipSprite.alpha = FlxMath.remapToRange(skipSprite.amount, 0.025, 1, 0, 1);
	}

	public function play() videoSprite?.play();
	public function resume() videoSprite?.resume();
	public function pause() videoSprite?.pause();
	#end
}