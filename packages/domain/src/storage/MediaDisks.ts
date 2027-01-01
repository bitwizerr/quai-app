import { type DiskHolds, type DiskSpace, type LibraryService, say } from "@quai/api"
import { Effect, Option } from "effect"
import type { LinkedHome } from "../home/HomeLink.ts"
import type { HomeReads } from "../home/HomeReads.ts"
import { arrLibrary, type DiskSpaces, type RootFolders } from "../integrations/arr.ts"

const arrServices = ["radarr", "sonarr"] as const satisfies ReadonlyArray<LibraryService>

const readsOf = <S extends LibraryService>(service: S) => {
  const { mountsRead, rootFoldersRead } = arrLibrary(service)
  return { mounts: mountsRead, roots: rootFoldersRead }
}

/** Radarr's and Sonarr's disk lists and root folders, each read once. */
export const diskReads = { radarr: readsOf("radarr"), sonarr: readsOf("sonarr") } as const

/**
 * What one service sees of the disks: its mounts, and its root folders when the service answered
 * them.
 */
export interface DiskView {
  readonly service: LibraryService
  readonly mounts: DiskSpaces
  readonly roots?: RootFolders
}

/** A disk that holds a Radarr or Sonarr root folder (GLOSSARY: media disk). */
export interface MediaDisk extends DiskSpace {
  /** Stable while the disk is the same: from its size, which no service names differently. */
  readonly id: string
  readonly name: string
  readonly holds: ReadonlyArray<DiskHolds>
}

/** What a library service's root folders hold, as a disk says it. */
export const holdsOf: Record<LibraryService, DiskHolds> = { radarr: "movies", sonarr: "shows" }

const holdsNames: Record<DiskHolds, string> = {
  movies: say("mediaDisks.movies"),
  shows: say("mediaDisks.shows")
}

/** Below this, two readings of the same size are the same disk read a moment apart. */
const sameDiskFreeBytes = 1e9

const sameFreeSpace = (left: number, right: number) => Math.abs(left - right) < sameDiskFreeBytes

type Mount = DiskSpaces[number]
type MediaMount = { readonly root?: string; readonly mount: Mount; readonly source: LibraryService }

const folderPrefix = (path: string) => path.endsWith("/") ? path : `${path}/`

/** The mount a root folder lives on: the longest mount path it starts with. */
export const mountOf = <M extends { readonly path: string }>(root: string, mounts: ReadonlyArray<M>): M | undefined => {
  const folder = folderPrefix(root)
  const inside = (mount: M) => mount.path === "/" || folder.startsWith(folderPrefix(mount.path))
  return mounts.filter(inside).sort((left, right) => right.path.length - left.path.length)[0]
}

/** A service can read the folder's free space but omit its mount. A more specific mount
 * from the other service can fill the gap only when its reading agrees with the folder. */
const rootMount = (
  root: RootFolders[number],
  view: DiskView,
  views: ReadonlyArray<DiskView>
): MediaMount | undefined => {
  const local = mountOf(root.path, view.mounts)
  const own = local && { mount: local, source: view.service }
  const free = root.freeSpace
  if (free == null || free < 0) return own
  if (local && sameFreeSpace(local.freeSpace, free)) return own
  const other = views.find((candidate) => candidate.service !== view.service)
  const shared = other && mountOf(root.path, other.mounts)
  const parent = folderPrefix(local?.path ?? "/")
  if (other && shared && folderPrefix(shared.path).length > parent.length && sameFreeSpace(shared.freeSpace, free)) {
    return { mount: shared, source: other.service }
  }
  // A folder with more free space than the whole disk cannot be on that disk.
  return local && free > local.totalSpace ? undefined : own
}

/** The mounts that hold the media: those of the root folders, else (no root folders) the largest. */
const mediaMounts = (view: DiskView, views: ReadonlyArray<DiskView>): ReadonlyArray<MediaMount> => {
  if (view.roots === undefined) {
    const largest = [...view.mounts].sort((left, right) => right.totalSpace - left.totalSpace)[0]
    return largest === undefined || largest.totalSpace <= 0 ? [] : [{ mount: largest, source: view.service }]
  }
  return view.roots.flatMap((root) => {
    const found = rootMount(root, view, views)
    return found === undefined || found.mount.totalSpace <= 0 ? [] : [{ ...found, root: root.path }]
  })
}

/** The disks and the root folders each library service sees on them. */
export interface MediaLayout {
  readonly disks: ReadonlyArray<MediaDisk>
  readonly diskFor: (service: string, folder: string) => string | undefined
}

interface MediaFolder {
  readonly path: string
  readonly service: LibraryService
}

interface Found extends DiskSpace {
  readonly folders: Array<MediaFolder>
  readonly mount: string
  readonly holds: Set<DiskHolds>
  readonly services: Set<LibraryService>
}

/**
 * The disk a service's mount is, among those found: one service reads all its mounts at once, so
 * its own mounts of the same size are one disk only when their free space matches (within 1 GB);
 * another service's view may be older (Quai Home sends a reading when it changes), so a disk of
 * the same size it saw is this one, the nearest in free space when there are twins.
 */
export const diskOf = (found: ReadonlyArray<Found>, service: LibraryService, disk: DiskSpace): Found | undefined => {
  const sized = found.filter((candidate) => candidate.totalBytes === disk.totalBytes)
  const own = sized.filter((candidate) => candidate.services.has(service))
  const same = own.find((candidate) => sameFreeSpace(candidate.freeBytes, disk.freeBytes))
  if (same !== undefined) return same
  const gap = (candidate: Found) => Math.abs(candidate.freeBytes - disk.freeBytes)
  return sized.filter((candidate) => !candidate.services.has(service)).sort((left, right) => gap(left) - gap(right))[0]
}

/** The share free, 0 to 1. */
export const freeShare = (disk: DiskSpace) => disk.freeBytes / disk.totalBytes

const slug = (path: string) => path.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "") || "root"

/**
 * The media disks the services see, fullest first. Radarr's `/downloads` and Sonarr's `/data` are
 * the same disk when they are the same size (`diskOf`); a service's two mounts of the same size
 * and free space are one disk seen twice.
 */
export const mediaDisks = (views: ReadonlyArray<DiskView>): ReadonlyArray<MediaDisk> => mediaLayout(views).disks

/** The same disk identities for the readings, the alerts and the marks of each service's folders. */
export const mediaLayout = (views: ReadonlyArray<DiskView>): MediaLayout => {
  const found: Array<Found> = []
  // A shared disk keeps the first service's mount for both its name and its id.
  for (const view of views) {
    for (const { mount, source, root } of mediaMounts(view, views)) {
      const disk = { freeBytes: mount.freeSpace, totalBytes: mount.totalSpace }
      // The service that measured the disk can differ from the one whose files it holds.
      const known = diskOf(found, source, disk)
      const folders = root === undefined ? [] : [{ path: root, service: view.service }]
      if (known === undefined) {
        found.push({
          ...disk,
          folders,
          mount: mount.path,
          holds: new Set([holdsOf[view.service]]),
          services: new Set([source])
        })
      } else {
        known.folders.push(...folders)
        known.holds.add(holdsOf[view.service])
        known.services.add(source)
      }
    }
  }
  const sizes = new Map<number, number>()
  for (const disk of found) sizes.set(disk.totalBytes, (sizes.get(disk.totalBytes) ?? 0) + 1)
  const folders: Array<MediaFolder & { diskId: string }> = []
  const disks = found.map((disk): MediaDisk => {
    const holds = (["movies", "shows"] as const).filter((kind) => disk.holds.has(kind))
    // Two disks of the same size: their mount tells them apart.
    const twin = (sizes.get(disk.totalBytes) ?? 0) > 1
    const id = `d${disk.totalBytes}${twin ? `-${slug(disk.mount)}` : ""}`
    const name = holds.map((kind) => holdsNames[kind]).join(" · ")
    const repeated = found.some((other) =>
      other !== disk && other.holds.size === holds.length && holds.every((kind) => other.holds.has(kind))
    )
    for (const folder of disk.folders) folders.push({ ...folder, diskId: id })
    return {
      id,
      name: repeated ? `${name} (${disk.mount})` : name,
      holds,
      freeBytes: disk.freeBytes,
      totalBytes: disk.totalBytes
    }
  }).sort((left, right) => freeShare(left) - freeShare(right))
  return {
    disks,
    diskFor: (service: string, folder: string) =>
      mountOf(folder, folders.filter((root) => root.service === service))?.diskId
  }
}

/** What Fills It spans the library. Never sum a partial reading or count a shared disk twice. */
export const combinedSpace = (
  media: { disks: ReadonlyArray<MediaDisk>; unavailable: ReadonlyArray<LibraryService> }
) => {
  if (media.unavailable.length > 0 || media.disks.length < 2) return {}
  const mediaDiskSpace = {
    freeBytes: media.disks.reduce((sum, disk) => sum + disk.freeBytes, 0),
    totalBytes: media.disks.reduce((sum, disk) => sum + disk.totalBytes, 0)
  }
  return { mediaDiskSpace }
}

/**
 * The media disks now, read through Quai Home: each service's disks and root folders. A service
 * that didn't answer is listed as unavailable and left out; the others still count.
 */
export const readMediaDisks = (reads: HomeReads["Service"], home: Pick<LinkedHome, "services">) =>
  Effect.gen(function*() {
    const reached = arrServices.filter((service) => home.services.includes(service))
    const views = yield* Effect.forEach(reached, (service) =>
      Effect.all({
        mounts: reads.read(diskReads[service].mounts),
        roots: reads.read(diskReads[service].roots)
      }).pipe(Effect.map(({ mounts, roots }) =>
        Option.map(mounts, (list): DiskView => ({
          service,
          mounts: list,
          ...(Option.isSome(roots) ? { roots: roots.value } : {})
        }))
      )), { concurrency: "unbounded" })
    const read = views.flatMap((view) => Option.isSome(view) ? [view.value] : [])
    return {
      disks: mediaDisks(read),
      unavailable: reached.filter((_, index) => Option.isNone(views[index]!))
    }
  })
