/// Faz uma conta demorada fora da thread principal e leva até ela o cancelamento de quem espera.
///
/// `Task.detached` sozinho não recebe esse cancelamento: a conta abandonada iria até o fim.
public func offMain<Value: Sendable>(_ work: @escaping @Sendable () -> Value) async -> Value {
    let job = Task.detached(priority: .userInitiated, operation: work)
    return await withTaskCancellationHandler { await job.value } onCancel: { job.cancel() }
}
