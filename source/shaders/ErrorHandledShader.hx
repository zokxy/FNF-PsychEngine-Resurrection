package shaders;

import flixel.system.FlxAssets.FlxShader;
import flixel.addons.display.FlxRuntimeShader;
import lime.graphics.opengl.GLProgram;
import lime.app.Application;

class ErrorHandledShader extends FlxShader implements IErrorHandler
{
	public var shaderName:String = '';
	public dynamic function onError(error:Dynamic):Void {}
	public function new(?shaderName:String)
	{
		this.shaderName = shaderName;
		super();
	}

	override function __createGLProgram(vertexSource:String, fragmentSource:String):GLProgram
	{
		try
		{
			final res = super.__createGLProgram(vertexSource, fragmentSource);
			return res;
		}
		catch (error)
		{
			ErrorHandledShader.crashSave(this.shaderName, error, onError);
			return null;
		}
	}
	
	public static function crashSave(shaderName:String,error:Dynamic,onError:Dynamic)
	{
		if(shaderName==null) shaderName='unnamed';
		var title='Error on Shader: "$shaderName"';
		trace(error);

		#if !debug
		var safe=shaderName.replace('/','_').replace('\\','_').replace(':','_');
		var date=Date.now().toString().replace(" ","_").replace(":","'");
		var path='./crash/shader_${safe}_${date}.txt';
		try
		{
			if(!FileSystem.exists('./crash/')) FileSystem.createDirectory('./crash/');
			File.saveContent(path,Std.string(error));
			Application.current.window.alert('Error log saved at: $path',title);
		}
		catch(_:Dynamic)
		{
			Application.current.window.alert(Std.string(error),title);
		}
		#else
		Application.current.window.alert('Error logs aren\'t created on debug builds, check the trace log instead.',title);
		#end

		if(onError!=null) onError(error);
	}
}

class ErrorHandledRuntimeShader extends FlxRuntimeShader implements IErrorHandler
{
	public var shaderName:String = '';
	public dynamic function onError(error:Dynamic):Void {}
	public function new(?shaderName:String, ?fragmentSource:String, ?vertexSource:String)
	{
		this.shaderName = shaderName;
		super(fragmentSource, vertexSource);
	}

	override function __createGLProgram(vertexSource:String, fragmentSource:String):GLProgram
	{
		try
		{
			final res = super.__createGLProgram(vertexSource, fragmentSource);
			return res;
		}
		catch (error)
		{
			ErrorHandledShader.crashSave(this.shaderName, error, onError);
			return null;
		}
	}
}

interface IErrorHandler
{
	public var shaderName:String;
	public dynamic function onError(error:Dynamic):Void;
}