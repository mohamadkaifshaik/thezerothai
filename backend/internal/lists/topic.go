package lists

import (
	listsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/lists/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

// Topic is what a list is about, as stored in lists/{id}.topic; "" when its owner chose none.
type Topic string

// The topics (lists.proto ListTopic).
const (
	TopicFood     Topic = "food"
	TopicOutdoors Topic = "outdoors"
	TopicSports   Topic = "sports"
	TopicArt      Topic = "art"
	TopicCity     Topic = "city"
	TopicReading  Topic = "reading"
)

var topicsByProto = map[listsv1.ListTopic]Topic{
	listsv1.ListTopic_LIST_TOPIC_UNSPECIFIED: "",
	listsv1.ListTopic_LIST_TOPIC_FOOD:        TopicFood,
	listsv1.ListTopic_LIST_TOPIC_OUTDOORS:    TopicOutdoors,
	listsv1.ListTopic_LIST_TOPIC_SPORTS:      TopicSports,
	listsv1.ListTopic_LIST_TOPIC_ART:         TopicArt,
	listsv1.ListTopic_LIST_TOPIC_CITY:        TopicCity,
	listsv1.ListTopic_LIST_TOPIC_READING:     TopicReading,
}

func topicFromProto(t listsv1.ListTopic) (Topic, error) {
	topic, ok := topicsByProto[t]
	if !ok {
		return "", apierr.Validation("topic", "topic is not one of the list topics")
	}
	return topic, nil
}

// topicToProto is UNSPECIFIED for a stored value this version does not know.
func topicToProto(topic Topic) listsv1.ListTopic {
	for p, t := range topicsByProto {
		if t == topic {
			return p
		}
	}
	return listsv1.ListTopic_LIST_TOPIC_UNSPECIFIED
}
