import Foundation

/// مجموعة عناصر تحت عنوان مجموعة واحدة (group = nil تعني "بدون مجموعة")
struct GroupBucket<Item>: Identifiable {
    let group: ItemGroup?
    let items: [Item]

    var id: String { group?.id.uuidString ?? "none" }
}

enum GroupBucketing {
    /// يوزّع العناصر على المجموعات بترتيبها، وما لا مجموعة له (أو مجموعته محذوفة) يذهب لآخر القائمة
    static func buckets<Item>(
        _ items: [Item],
        groups: [ItemGroup],
        groupID: (Item) -> UUID?
    ) -> [GroupBucket<Item>] {
        let knownIDs = Set(groups.map(\.id))

        var result: [GroupBucket<Item>] = groups.compactMap { group in
            let matched = items.filter { groupID($0) == group.id }
            return matched.isEmpty ? nil : GroupBucket(group: group, items: matched)
        }

        let ungrouped = items.filter { item in
            guard let id = groupID(item) else { return true }
            return !knownIDs.contains(id)
        }
        if !ungrouped.isEmpty {
            result.append(GroupBucket(group: nil, items: ungrouped))
        }
        return result
    }
}
