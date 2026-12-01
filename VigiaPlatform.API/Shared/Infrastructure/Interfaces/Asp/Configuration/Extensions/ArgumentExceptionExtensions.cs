namespace VigiaPlatform.API.Shared.Infrastructure.Interfaces.Asp.Configuration.Extensions;

public static class ArgumentExceptionExtensions
{
    /// <summary>
    /// Returns the message without the " (Parameter 'name')" suffix that .NET appends
    /// when the exception carries a parameter name, so API clients only see the reason.
    /// </summary>
    public static string ClientMessage(this ArgumentException exception) =>
        exception.ParamName is null
            ? exception.Message
            : exception.Message.Replace($" (Parameter '{exception.ParamName}')", string.Empty);
}
