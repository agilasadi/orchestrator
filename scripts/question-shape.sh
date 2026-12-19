#!/usr/bin/env bash
# The shape of a question someone answers in one word: one sentence, the case as the reader knows it and then the
# pick, at most 30 words, ending in "?", with no count, no reason and none of the words the work uses for itself.
# Text in double quotes (a label, a status, a message on screen) counts as words and is left out of every other
# check. Each question not in that shape prints one line, its start and what is wrong, then one line on how to ask
# it; the exit is 1. Drafts and open questions (topics.sh) and the band's dialogs pass through here.
#   question-shape.sh <question>...
#   question-shape.sh --lines <line>...   each argument a line of a draft: only a line that asks something, a "?"
#                                         outside its links, code and quotes, is a question
set -uo pipefail

lines=0
[ "${1-}" != --lines ] || { lines=1; shift; }
[ $# -gt 0 ] || { echo 'question-shape.sh: no question given' >&2; exit 2; }

LINES="$lines" exec perl -CSA -Mutf8 -e '
use strict;
use warnings;

my $MAX_WORDS = 30;
my $MONTH = qr/(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]*\.?/;
my $REASON = qr/\b(because|due to|so that|which means|as a result)\b|,\s*(so)\b/i;
my $OWN_WORD = qr/\b(rules?|bugs?|code|verdicts?|records?|replay(?:s|ed)?|mirrors?|sync(?:s|ed)?|events?|seeders?|migrations?|endpoints?|quer(?:y|ies))\b/i;
my $COUNT = qr/(?<![\w#.\/-])(\d[\d,.]*%?)(?![\w\/-])/;

my $wrong_any = 0;
for my $given (@ARGV) {
  my $text = $given =~ s/\[([^\[\]]*)\]\([^()\s]*\)/$1/gr =~ s{\bhttps?://\S+}{}gr;
  my $words = () = $text =~ /\S+/g;
  my $bare = $text =~ s/`[^`]*`/ code /gr =~ s/"[^"]*"|\x{201C}[^\x{201D}]*\x{201D}/ quoted /gr;
  next if $ENV{LINES} && $bare !~ /\?/;
  my $plain = $bare =~ s/\b\d{1,2}\s+$MONTH(?=\W|$)|\b$MONTH\s+\d{1,2}\b|\b\d{1,2}:\d{2}\b/ day /gr;
  my @wrong;
  my @sentences = grep { /\w/ } split /(?<=[.!?])\s+/, $bare;
  push @wrong, scalar(@sentences) . " sentences, not one" if @sentences > 1;
  push @wrong, "no \"?\" at its end" unless $bare =~ /\?[\s)]*$/;
  push @wrong, "$words words, at most $MAX_WORDS" if $words > $MAX_WORDS;
  push @wrong, "a count, $1" if $plain =~ $COUNT;
  if ($bare =~ $REASON) { push @wrong, "a reason, \"" . lc($1 // $2) . "\"" }
  my %seen;
  push @wrong, map { "the work\x{2019}s own word \"$_\"" } grep { !$seen{s/(?:s|ed)$//r}++ } map { lc } $bare =~ /$OWN_WORD/g;
  next unless @wrong;
  $wrong_any = 1;
  my $start = $given =~ s/\s+/ /gr;
  $start = substr($start, 0, 60) . "\x{2026}" if length($start) > 61;
  print "\"$start\": " . join(" \x{b7} ", @wrong) . "\n";
}
exit 0 unless $wrong_any;
print "Ask it as one sentence: the case as the reader knows it, then the pick, at most $MAX_WORDS words, with no count,"
  . " no reason and none of the work\x{2019}s own words; a label they see goes in double quotes.\n";
exit 1;
' -- "$@"
