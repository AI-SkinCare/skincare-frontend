import Foundation

/// 예전 로컬 일일 기록(`DailySkinJournal`, 기기 저장)을 지운다 (new_new기획 §0·§4).
/// 기록은 이제 분석 1건(설문 + AI 결과)에서만 생기므로 기기에 남은 `skin-diary-*` 폴더는 쓸모가 없다.
enum LegacyJournalCleanup {
    static func run(fileManager: FileManager = .default) {
        guard let support = try? fileManager.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                 appropriateFor: nil, create: false),
              let names = try? fileManager.contentsOfDirectory(atPath: support.path) else { return }
        for name in names where name.hasPrefix("skin-diary-") {
            try? fileManager.removeItem(at: support.appendingPathComponent(name))
        }
    }
}
