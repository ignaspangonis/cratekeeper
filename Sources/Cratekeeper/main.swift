import Foundation

if CommandLine.arguments.contains("--print-deck") {
    CommandLineDeck.run(Array(CommandLine.arguments.dropFirst()))
} else {
    CratekeeperApp.main()
}
