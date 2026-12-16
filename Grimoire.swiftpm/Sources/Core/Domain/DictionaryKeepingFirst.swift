import Foundation

extension Dictionary {
    /// Like `init(uniqueKeysWithValues:)`, but a repeated key keeps its first value instead of
    /// stopping the app. Lists read from storage (recent notebooks, page ids after a merge,
    /// template fields) can repeat a key; the quick switcher crashed on one (E17).
    init<S: Sequence>(keepingFirst pairs: S) where S.Element == (Key, Value) {
        self.init(pairs, uniquingKeysWith: { first, _ in first })
    }
}
