"""yt-dlp plugin postprocessors for deduplicated multi-audio downloads."""

import os
import re
import subprocess
import urllib.parse

from yt_dlp.postprocessor.common import PostProcessor
from yt_dlp.postprocessor.ffmpeg import FFmpegExtractAudioPP, FFmpegPostProcessor
from yt_dlp.utils import PostProcessingError, prepend_extension, replace_extension

__all__ = ['MultiAudioSelectPP', 'MultiAudioMusicPP', 'MultiAudioMetaPP']

_NOISE_SUFFIX_RE = re.compile(
    r',\s*(?:low|medium|high|ulq|drc|ai-upscaled|damaged|missing pot)\b.*$',
    re.IGNORECASE,
)
_NOISE_TOKEN_RE = re.compile(
    r'\((?:default|original)\)|-\s*dubbed|\boriginal\b',
    re.IGNORECASE,
)


def _parse_xtags(url):
    if not url:
        return {}
    query = urllib.parse.parse_qs(urllib.parse.urlparse(url).query)
    raw_xtags = (query.get('xtags') or [''])[0]
    tags = {}
    for part in raw_xtags.split(':'):
        if '=' in part:
            key, val = part.split('=', 1)
            tags[key.strip().lower()] = val.strip().lower()
    return tags


def _track_role(fmt):
    """Return ('original' | 'dubbed' | 'secondary' | 'track') and whether to exclude."""
    lang = (fmt.get('language') or '').strip().lower()
    note = (fmt.get('format_note') or '').lower()
    xtags = _parse_xtags(fmt.get('url'))
    acont = xtags.get('acont', '')

    is_descriptive = (
        lang.endswith('-desc')
        or 'descriptive' in note
        or acont == 'descriptive'
    )
    is_autodub = (
        acont == 'dubbed-auto'
        or 'auto-dubbed' in note
        or 'auto dubbed' in note
        or 'autodub' in note
    )
    if is_descriptive or is_autodub:
        return 'excluded', True

    if acont == 'original' or 'original' in note or fmt.get('language_preference') == 10:
        return 'original', False
    if acont == 'secondary' or 'secondary' in note:
        return 'secondary', False
    if acont == 'dubbed' or 'dubbed' in note:
        return 'dubbed', False
    return 'track', False


def _track_group_key(fmt, role):
    lang = (fmt.get('language') or '').strip().lower()
    # Collapse 'dubbed' and unlabeled 'track' into one group so DASH (xtags)
    # and HLS/other client variants of the same language deduplicate cleanly.
    bucket = role if role in ('original', 'secondary') else 'track'
    return (lang, bucket)


def _order_audio_tracks(tracks_with_roles):
    """Order tracks so mergeall (which iterates backwards) places Original as a:0."""
    # Stable two-pass Timsort:
    # 1. Language descending so equal-priority dubs end up alphabetical in a:1..a:n.
    # 2. Priority ascending so highest-priority track (original) lands at [-1] -> a:0.
    ordered = sorted(
        tracks_with_roles,
        key=lambda item: (item[0].get('language') or '').lower(),
        reverse=True,
    )
    ordered.sort(
        key=lambda item: (
            1 if item[1] == 'original' else 0,
            item[0].get('language_preference') if item[0].get('language_preference') is not None else -1,
            1 if '(default)' in (item[0].get('format_note') or '').lower() else 0,
        ),
    )
    return ordered


def _format_track_title(fmt, role, has_original):
    note = (fmt.get('format_note') or '').strip()
    base = _NOISE_SUFFIX_RE.sub('', note)
    base = _NOISE_TOKEN_RE.sub('', base)
    base = re.sub(r'\s+', ' ', base).strip(' ,-/')
    if not base:
        base = (fmt.get('language') or '').strip()

    if role == 'original':
        return f'{base} (Original)' if base else 'Original'
    if role == 'dubbed' or (has_original and role == 'track'):
        return f'{base} (Dubbed)' if base else 'Dubbed'
    if role == 'secondary':
        return f'{base} (Secondary)' if base else 'Secondary'
    return base


class MultiAudioSelectPP(PostProcessor):
    """Filter out AI auto-dubs/descriptive audio and deduplicate formats per track."""

    def __init__(self, downloader=None, mode='video'):
        super().__init__(downloader)
        self._mode = mode

    def run(self, info):
        formats = info.get('formats')
        if not formats or self.get_param('listformats'):
            return [], info

        req_format = self.get_param('format') or ''
        if req_format and 'mergeall' not in req_format:
            return [], info

        non_audio = []
        audio_only = []
        for fmt in formats:
            if fmt.get('vcodec') == 'none' and fmt.get('acodec') != 'none':
                audio_only.append(fmt)
            else:
                non_audio.append(fmt)

        if not audio_only:
            if self._mode == 'music' and self._downloader:
                self._downloader.params['final_ext'] = 'opus'
            return [], info

        candidates = []
        for fmt in audio_only:
            role, excluded = _track_role(fmt)
            if not excluded:
                candidates.append((fmt, role))

        if not candidates:
            # Safety fallback if an entry only exposes excluded-tagged audio.
            candidates = [(fmt, _track_role(fmt)[0]) for fmt in audio_only]

        # yt-dlp sorts formats worst -> best, so iterating forward keeps the best per group.
        deduped = {}
        for fmt, role in candidates:
            deduped[_track_group_key(fmt, role)] = (fmt, role)

        ordered = _order_audio_tracks(list(deduped.values()))
        info['formats'] = non_audio + [fmt for fmt, _ in ordered]

        if self._mode == 'music' and self._downloader:
            self._downloader.params['final_ext'] = 'mka' if len(ordered) >= 2 else 'opus'

        return [], info


class MultiAudioMusicPP(FFmpegPostProcessor):
    """Use .mka for multi-track music and .opus for single-track music."""

    def run(self, info):
        filepath = info.get('filepath')
        if not filepath or not os.path.exists(filepath):
            return [], info

        if not info.get('__real_download') and info.get('ext') in ('opus', 'mka'):
            return [], info

        audio_fmts = [
            f for f in (info.get('requested_formats') or [info])
            if f.get('acodec') != 'none'
        ]
        if len(audio_fmts) >= 2:
            if info.get('ext') == 'mka':
                return [], info
            new_path = replace_extension(filepath, 'mka', info.get('ext'))
            if os.path.exists(new_path) and self.get_param('nopostoverwrites'):
                self.to_screen(f'Post-process file {new_path} exists, skipping')
                return [], info
            self.to_screen(f'Remuxing multi-track audio to "{new_path}"')
            self.run_ffmpeg(filepath, new_path, ['-map', '0', '-vn', '-dn', '-ignore_unknown', '-c', 'copy'])
            info['filepath'] = new_path
            info['ext'] = 'mka'
            return [filepath], info

        extract_pp = FFmpegExtractAudioPP(
            self._downloader,
            preferredcodec='opus',
            nopostoverwrites=self.get_param('nopostoverwrites', False),
        )
        return extract_pp.run(info)


class MultiAudioMetaPP(FFmpegPostProcessor):
    """Mark original audio as sole default and tag stream titles/dispositions."""

    _SUPPORTED_EXTS = ('mkv', 'mka', 'mp4', 'mov', 'webm')

    def _probe_audio_count(self, filepath):
        ffprobe_bin = self._paths.get('ffprobe') or 'ffprobe'
        out = subprocess.check_output(
            [ffprobe_bin, '-v', 'error', '-select_streams', 'a', '-show_entries', 'stream=index', '-of', 'csv=p=0', filepath],
            text=True,
        )
        return len([line for line in out.splitlines() if line.strip()])

    def run(self, info):
        filepath = info.get('filepath')
        if (
            not filepath
            or not os.path.exists(filepath)
            or not info.get('__real_download')
            or info.get('ext') not in self._SUPPORTED_EXTS
        ):
            return [], info

        audio_fmts = [
            f for f in (info.get('requested_formats') or [])
            if f.get('acodec') != 'none'
        ]
        if len(audio_fmts) < 2:
            return [], info

        try:
            actual_count = self._probe_audio_count(filepath)
        except Exception as err:
            self.report_warning(f'Skipping audio stream tagging ({err})')
            return [], info

        if actual_count != len(audio_fmts):
            return [], info

        roles = [_track_role(f)[0] for f in audio_fmts]
        has_original = 'original' in roles

        opts = ['-map', '0', '-c', 'copy']
        for idx, (fmt, role) in enumerate(zip(audio_fmts, roles)):
            disp_parts = []
            if idx == 0:
                disp_parts.append('default')
            if role == 'original':
                disp_parts.append('original')
            elif role == 'dubbed' or (has_original and role == 'track'):
                disp_parts.append('dub')

            opts.extend([f'-disposition:a:{idx}', '+'.join(disp_parts) if disp_parts else '0'])

            title = _format_track_title(fmt, role, has_original)
            if title:
                opts.extend([f'-metadata:s:a:{idx}', f'title={title}'])

        temp_path = prepend_extension(filepath, 'meta_temp')
        try:
            self.to_screen(f'Tagging {len(audio_fmts)} audio tracks in "{filepath}"')
            self.run_ffmpeg(filepath, temp_path, opts)
            os.replace(temp_path, filepath)
        except PostProcessingError as err:
            if os.path.exists(temp_path):
                os.remove(temp_path)
            raise PostProcessingError(f'Failed to tag multi-audio metadata: {err.msg}')

        return [], info
